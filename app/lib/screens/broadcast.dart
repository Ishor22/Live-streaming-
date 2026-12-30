import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart' hide Session;
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/api.dart';
import '../core/images.dart';
import '../core/live_room.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/live.dart';
import '../widgets/report.dart';

enum _Permission { checking, granted, denied, blocked }

/// Camera preview and settings, then the live broadcast itself.
class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});

  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> with WidgetsBindingObserver {
  late final Session _session = context.read<Session>();
  final _title = TextEditingController();
  _Permission _permission = _Permission.checking;
  LocalVideoTrack? _camera;
  String? _cameraError;
  CameraPosition _position = CameraPosition.front;
  bool _mic = true;
  bool _starting = false;
  bool _switching = false;

  LiveRoom? _live;
  String? _url, _token;
  DateTime? _startedAt;
  Timer? _clock, _thumbnail;
  bool _finished = false;
  Duration _duration = Duration.zero;

  bool get _onAir => _startedAt != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prepare();
  }

  Future<void> _prepare() async {
    final result = await [Permission.camera, Permission.microphone].request();
    if (!mounted) return;
    if (result.values.every((s) => s.isGranted)) {
      setState(() => _permission = _Permission.granted);
      await _openCamera();
    } else {
      setState(
        () => _permission = result.values.any((s) => s.isPermanentlyDenied) ? _Permission.blocked : _Permission.denied,
      );
    }
  }

  Future<void> _openCamera() async {
    setState(() => _cameraError = null);
    try {
      final track = await LocalVideoTrack.createCameraTrack(
        CameraCaptureOptions(cameraPosition: _position, params: VideoParametersPresets.h720_169),
      );
      if (!mounted) {
        await track.stop();
        return;
      }
      setState(() => _camera = track);
    } catch (_) {
      if (mounted) setState(() => _cameraError = 'The camera could not be opened. Close other apps using it.');
    }
  }

  Future<void> _setPosition(CameraPosition position) async {
    final track = _camera;
    if (track == null || position == _position || _switching) return;
    setState(() => _switching = true);
    try {
      await track.setCameraPosition(position);
      if (mounted) setState(() => _position = position);
    } catch (_) {
      if (mounted) showMessage(context, 'Could not switch camera');
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _flip() => _setPosition(_position == CameraPosition.front ? CameraPosition.back : CameraPosition.front);

  Future<void> _toggleMic(bool value) async {
    setState(() => _mic = value);
    try {
      await _live?.room.localParticipant?.setMicrophoneEnabled(value);
    } catch (_) {
      if (mounted) {
        setState(() => _mic = !value);
        showMessage(context, 'Could not change the microphone');
      }
    }
  }

  Future<void> _start() async {
    final title = _title.text.trim();
    if (title.isEmpty) return showMessage(context, 'Enter a title for your live');
    if (_camera == null) return showMessage(context, 'The camera is not ready yet');
    FocusScope.of(context).unfocus();
    setState(() => _starting = true);
    String? id;
    try {
      final created = await _session.api.post('/streams', {'title': title});
      id = (created['stream'] as Json)['id'] as String;
      _url = created['url'] as String;
      _token = created['token'] as String;
      final live = _live = LiveRoom(_session.api, id, isHost: true);
      await _publish(live);
      await _confirmLive(id);
      if (!mounted) {
        await _session.api.post('/streams/$id/end');
        return;
      }
      live.addListener(_onRoom);
      WakelockPlus.enable().ignore();
      setState(() => _startedAt = DateTime.now());
      _clock = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() => _duration = DateTime.now().difference(_startedAt!)),
      );
      _thumbnail = Timer(const Duration(seconds: 3), _sendThumbnail);
    } catch (e) {
      if (id != null) _session.api.post('/streams/$id/end').ignore();
      final failed = _live;
      _live = null;
      failed?.dispose();
      // Release the old capture before reopening the preview.
      final old = _camera;
      _camera = null;
      await old?.stop();
      if (mounted) {
        showMessage(context, e is ApiException ? e : 'Could not start the live. Check your connection.');
        unawaited(_openCamera());
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _publish(LiveRoom live) async {
    await live.connect(_url!, _token!);
    final me = live.room.localParticipant!;
    await me.publishVideoTrack(_camera!);
    await me.setMicrophoneEnabled(true);
    if (!_mic) await me.setMicrophoneEnabled(false);
  }

  Future<void> _confirmLive(String id) async {
    for (var attempt = 0; ; attempt++) {
      try {
        await _session.api.post('/streams/$id/start');
        return;
      } on ApiException catch (e) {
        if (e.code != 'not_publishing' || attempt >= 3) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  /// A still frame for the home screen, refreshed once a minute.
  Future<void> _sendThumbnail() async {
    final live = _live, track = _camera;
    if (live == null || track == null || _finished) return;
    if (!track.muted) {
      try {
        final frame = await track.mediaStreamTrack.captureFrame();
        final image = await toUploadJpeg(frame.asUint8List(), width: 360);
        if (image != null) await _session.api.put('/streams/${live.streamId}/thumbnail', {'image': image});
      } catch (e) {
        debugPrint('thumbnail skipped: $e');
      }
    }
    if (mounted && !_finished) _thumbnail = Timer(const Duration(seconds: 60), _sendThumbnail);
  }

  void _onRoom() {
    if (_live?.state == LiveState.ended && !_finished) _finish('Your live was ended.');
  }

  /// The SDK gave up reconnecting. The server holds the stream open for a minute.
  Future<void> _reconnect() async {
    final old = _live!;
    setState(() => _starting = true);
    try {
      final details = await _session.api.get('/streams/${old.streamId}');
      if ((details['stream'] as Json)['status'] == 'ended') {
        await _finish('Your live ended while you were disconnected.');
        return;
      }
      old.removeListener(_onRoom);
      final next = LiveRoom(_session.api, old.streamId, isHost: true)
        ..likeCount = old.likeCount
        ..comments.addAll(old.comments);
      _live = next..addListener(_onRoom);
      old.dispose();
      final track = _camera;
      _camera = null;
      await track?.stop();
      await _openCamera();
      await _publish(next);
    } catch (_) {
      if (mounted) showMessage(context, 'Still offline. Try again in a moment.');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _confirmEnd() async {
    final yes = await confirm(
      context,
      title: 'End your live?',
      detail: 'Viewers will be disconnected. You cannot resume this broadcast.',
      action: 'End Live',
    );
    if (yes && mounted) await _finish(null);
  }

  Future<void> _finish(String? note) async {
    if (_finished) return;
    _finished = true;
    _clock?.cancel();
    _thumbnail?.cancel();
    final live = _live!;
    final viewers = live.viewers;
    final likes = live.likeCount;
    try {
      await _session.api.post('/streams/${live.streamId}/end');
    } on ApiException catch (e) {
      // Leaving the room below still ends it after the server's grace period.
      debugPrint('end failed: $e');
    }
    await live.room.disconnect();
    WakelockPlus.disable().ignore();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Live ended'),
        content: Text(
          '${note == null ? '' : '$note\n\n'}Duration: ${_format(_duration)}\n'
          'Viewers at the end: $viewers\nLikes: ${compactCount(likes)}',
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      ),
    );
    if (mounted) context.canPop() ? context.pop() : context.go('/');
  }

  /// Camera and mic are switched off whenever the app is not on screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final me = _live?.room.localParticipant;
    if (!_onAir || _finished) {
      // Returning from the system settings page after granting permission.
      if (state == AppLifecycleState.resumed && _permission == _Permission.blocked) _prepare();
      return;
    }
    if (me == null) return;
    if (state == AppLifecycleState.paused) {
      me.setCameraEnabled(false).ignore();
      me.setMicrophoneEnabled(false).ignore();
    } else if (state == AppLifecycleState.resumed) {
      me.setCameraEnabled(true).ignore();
      me.setMicrophoneEnabled(_mic).ignore();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _thumbnail?.cancel();
    if (_onAir && !_finished) _session.api.post('/streams/${_live!.streamId}/end').ignore();
    _live?.removeListener(_onRoom);
    _live?.dispose();
    _camera?.stop().ignore();
    WakelockPlus.disable().ignore();
    _title.dispose();
    super.dispose();
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours > 0 ? '${d.inHours}:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  Widget _preview({double radius = 0}) {
    final track = _camera;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: AppColors.surface,
        child: _cameraError != null
            ? StateMessage(
                icon: Icons.videocam_off_outlined,
                title: _cameraError!,
                action: 'Retry',
                onAction: _openCamera,
              )
            : track == null
            ? const Center(child: CircularProgressIndicator())
            : VideoTrackRenderer(
                track,
                fit: VideoViewFit.cover,
                mirrorMode: _position == CameraPosition.front ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_onAir && !_starting,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _onAir && !_finished) _confirmEnd();
    },
    child: _onAir ? _liveView() : _setupView(),
  );

  Widget _setupView() => Scaffold(
    appBar: AppBar(title: const Text('Start Live')),
    body: SafeArea(
      child: switch (_permission) {
        _Permission.checking => const Center(child: CircularProgressIndicator()),
        _Permission.denied || _Permission.blocked => StateMessage(
          icon: Icons.videocam_off_outlined,
          title: 'Camera and microphone needed',
          detail: 'They are used only while you preview or broadcast.',
          action: _permission == _Permission.blocked ? 'Open settings' : 'Allow access',
          onAction: _permission == _Permission.blocked ? openAppSettings : _prepare,
        ),
        _Permission.granted => LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: (box.maxHeight * .46).clamp(220, 520),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _preview(radius: 18),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: IconButton.filled(
                          tooltip: 'Switch camera',
                          style: IconButton.styleFrom(backgroundColor: Colors.black54),
                          onPressed: _switching ? null : _flip,
                          icon: const Icon(Icons.cameraswitch_outlined),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text('Live Title', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _title,
                  maxLength: 80,
                  decoration: const InputDecoration(counterText: '', hintText: 'Enter your live title...'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.camera_alt),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Text('Camera', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    DropdownMenu<CameraPosition>(
                      width: 130,
                      initialSelection: _position,
                      key: ValueKey(_position),
                      requestFocusOnTap: false,
                      onSelected: (p) => p == null ? null : _setPosition(p),
                      dropdownMenuEntries: const [
                        DropdownMenuEntry(value: CameraPosition.front, label: 'Front'),
                        DropdownMenuEntry(value: CameraPosition.back, label: 'Rear'),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(_mic ? Icons.mic : Icons.mic_off),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Text('Microphone', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Switch(value: _mic, onChanged: _toggleMic),
                  ],
                ),
                const SizedBox(height: 18),
                PrimaryButton(label: 'Start Live', icon: Icons.sensors_rounded, busy: _starting, onPressed: _start),
              ],
            ),
          ),
        ),
      },
    ),
  );

  Widget _liveView() => Scaffold(
    backgroundColor: Colors.black,
    body: ListenableBuilder(
      listenable: _live!,
      builder: (context, _) {
        final live = _live!;
        return Stack(
          fit: StackFit.expand,
          children: [
            _preview(),
            // Keeps controls and the status bar readable over a bright picture.
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0x99000000)],
                    stops: [0, .2, .6, 1],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const LiveBadge(),
                        const SizedBox(width: 8),
                        ViewerBadge(live.viewers),
                        const SizedBox(width: 8),
                        Text(
                          _format(_duration),
                          style: const TextStyle(fontWeight: FontWeight.w700, shadows: [Shadow(blurRadius: 4)]),
                        ),
                        const Spacer(),
                        FilledButton(
                          onPressed: _confirmEnd,
                          style: FilledButton.styleFrom(backgroundColor: AppColors.live, foregroundColor: Colors.white),
                          child: const Text('End Live'),
                        ),
                      ],
                    ),
                    if (live.state == LiveState.reconnecting)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Chip(label: Text('Reconnecting…')),
                      ),
                    if (live.state == LiveState.disconnected)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: PillButton(
                          label: 'Connection lost — reconnect',
                          onPressed: _starting ? null : _reconnect,
                        ),
                      ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: FractionallySizedBox(
                              heightFactor: .5,
                              alignment: Alignment.bottomCenter,
                              child: CommentList(comments: live.comments, onLongPress: _moderate),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RoundAction(icon: Icons.favorite, label: compactCount(live.likeCount), onTap: null),
                              RoundAction(icon: Icons.cameraswitch_outlined, label: 'Flip', onTap: _flip),
                              RoundAction(
                                icon: _mic ? Icons.mic : Icons.mic_off,
                                label: _mic ? 'Mic on' : 'Mic off',
                                color: _mic ? null : AppColors.live,
                                onTap: () => _toggleMic(!_mic),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  /// Long-press a comment to remove it or block its author.
  Future<void> _moderate(Comment c) async {
    if (c.user.id == _session.user?.id) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Remove comment'),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: Text('Block ${c.user.displayName}'),
              onTap: () => Navigator.pop(context, 'block'),
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Report comment'),
              onTap: () => Navigator.pop(context, 'report'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'report') return showReportSheet(context, {'commentId': c.id});
    if (choice == 'block' && !await blockUser(context, c.user.id)) return;
    try {
      await _session.api.delete('/comments/${c.id}');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e);
    }
  }
}
