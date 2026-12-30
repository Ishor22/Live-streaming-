import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart' hide Session;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/api.dart';
import '../core/live_room.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/live.dart';
import '../widgets/report.dart';

/// Full-screen viewing. Guests can watch and read; acting requires sign-in.
class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key, required this.streamId});
  final String streamId;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  late final Session _session = context.read<Session>();
  late LiveRoom _live = LiveRoom(_session.api, widget.streamId, isHost: false);
  final _input = TextEditingController();
  final _hearts = GlobalKey<FloatingHeartsState>();
  LiveStream? _stream;
  bool _following = false;
  String? _error;
  bool _sending = false;
  int _pendingLikes = 0;
  Timer? _likeTimer;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().ignore();
    _join();
  }

  Future<void> _join() async {
    setState(() => _error = null);
    try {
      final details = await _session.api.get('/streams/${widget.streamId}');
      if (!mounted) return;
      _stream = LiveStream.fromJson(details['stream'] as Json);
      _following = details['isFollowing'] as bool;
      if (_live.likeCount < _stream!.likeCount) _live.likeCount = _stream!.likeCount;
      if (!_stream!.isLive) return setState(_live.setEnded);
      setState(() {});
      final join = await _session.api.post('/streams/${widget.streamId}/token');
      if (!mounted) return;
      await _live.connect(join['url'] as String, join['token'] as String);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'stream_ended') return setState(_live.setEnded);
      setState(() => _error = e.message);
    } catch (e) {
      debugPrint('join failed: $e');
      if (mounted) setState(() => _error = 'Could not connect to the video. Check your connection.');
    }
  }

  /// A full disconnect (after the SDK gave up) needs a fresh room and token.
  Future<void> _retry() async {
    final old = _live;
    final next = LiveRoom(_session.api, widget.streamId, isHost: false)
      ..likeCount = old.likeCount
      ..comments.addAll(old.comments);
    setState(() => _live = next);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    await _join();
  }

  @override
  void dispose() {
    _likeTimer?.cancel();
    if (_pendingLikes > 0) _flushLikes();
    WakelockPlus.disable().ignore();
    _input.dispose();
    _live.dispose();
    super.dispose();
  }

  void _close() => context.canPop() ? context.pop() : context.go('/');

  Future<void> _like() async {
    if (!await requireLogin(context) || !mounted) return;
    _hearts.currentState?.burst();
    _pendingLikes++;
    _likeTimer ??= Timer(const Duration(milliseconds: 900), _flushLikes);
  }

  Future<void> _flushLikes() async {
    _likeTimer = null;
    final count = _pendingLikes.clamp(0, 30);
    _pendingLikes = 0;
    if (count == 0) return;
    final live = _live;
    try {
      final r = await _session.api.post('/streams/${widget.streamId}/likes', {'count': count});
      if (mounted) setState(() => live.likeCount = (r['likeCount'] as num).toInt());
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    if (!await requireLogin(context) || !mounted) return;
    setState(() => _sending = true);
    try {
      await _live.send(text);
      _input.clear();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _share() {
    final s = _stream;
    if (s == null) return;
    SharePlus.instance
        .share(ShareParams(text: '${s.host.displayName} is live: ${s.title}\n${_session.api.baseUrl}/s/${s.id}'))
        .ignore();
  }

  Future<void> _commentMenu(Comment c) async {
    if (c.user.id == _session.user?.id) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Report comment'),
              onTap: () => Navigator.pop(context, 'report'),
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: Text('Block ${c.user.displayName}'),
              onTap: () => Navigator.pop(context, 'block'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'report') await showReportSheet(context, {'commentId': c.id});
    if (choice == 'block' && mounted && await blockUser(context, c.user.id)) {
      setState(() => _live.comments.removeWhere((x) => x.user.id == c.user.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: ListenableBuilder(
      listenable: _live,
      builder: (context, _) {
        if (_live.state == LiveState.ended) {
          return SafeArea(
            child: StateMessage(
              icon: Icons.sensors_off_rounded,
              title: 'This live stream has ended',
              detail: _stream?.title,
              action: 'Back',
              onAction: _close,
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            _video(),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0xCC000000)],
                  stops: [0, .2, .55, 1],
                ),
              ),
            ),
            SafeArea(child: _overlay()),
            // Above the overlay, or the comment list would swallow taps on the button.
            if (_problem case final problem?)
              StateMessage(icon: Icons.wifi_off_rounded, title: problem, action: 'Reconnect', onAction: _retry),
          ],
        );
      },
    ),
  );

  /// Set when there is no video to show and the user can do something about it.
  /// Video wins over an earlier error: the SDK can still connect on its own
  /// retry after the first attempt timed out.
  String? get _problem {
    if (_live.hostVideo != null) return null;
    return _error ?? (_live.state == LiveState.disconnected ? 'You lost the connection.' : null);
  }

  Widget _video() {
    final track = _live.hostVideo;
    if (track != null) return VideoTrackRenderer(track, fit: VideoViewFit.cover);
    if (_problem != null) return const SizedBox.shrink();
    final waiting = _live.state == LiveState.connected;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(waiting ? 'The video is paused. Waiting for the host…' : 'Joining…'),
        ],
      ),
    );
  }

  Widget _overlay() {
    final s = _stream;
    final viewers = _live.state == LiveState.connected ? _live.viewers : (s?.viewerCount ?? 0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Column(
        children: [
          Row(
            children: [
              if (s != null) ...[
                GestureDetector(
                  onTap: () => context.push('/user/${s.host.id}'),
                  child: Avatar(url: s.host.avatarUrl, name: s.host.displayName, radius: 22, ring: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.host.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(viewerLabel(viewers), style: const TextStyle(fontSize: 12.5)),
                    ],
                  ),
                ),
                FollowButton(userId: s.host.id, following: _following, onChanged: (u) => _following = u.isFollowing),
              ] else
                const Spacer(),
              IconButton(tooltip: 'Exit live', onPressed: _close, icon: const Icon(Icons.close_rounded, size: 28)),
            ],
          ),
          if (_live.state == LiveState.reconnecting)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
              child: const Text('Reconnecting…', style: TextStyle(fontSize: 12)),
            ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FractionallySizedBox(
                    heightFactor: .55,
                    alignment: Alignment.bottomCenter,
                    child: CommentList(comments: _live.comments, onLongPress: _commentMenu),
                  ),
                ),
                const SizedBox(width: 8),
                SingleChildScrollView(
                  reverse: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FloatingHearts(key: _hearts),
                      RoundAction(icon: Icons.favorite, label: compactCount(_live.likeCount), onTap: _like),
                      RoundAction(icon: Icons.reply_rounded, label: 'Share', onTap: _share),
                      RoundAction(
                        icon: Icons.flag_outlined,
                        label: 'Report',
                        onTap: () => showReportSheet(context, {'streamId': widget.streamId}),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _composer(),
        ],
      ),
    );
  }

  Widget _composer() {
    final signedIn = context.watch<Session>().signedIn;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            readOnly: !signedIn,
            onTap: signedIn ? null : () => requireLogin(context),
            maxLength: 300,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              counterText: '',
              isDense: true,
              fillColor: Colors.black45,
              hintText: signedIn ? 'Type a message...' : 'Sign in to comment',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: Colors.white24),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        IconButton.filled(
          tooltip: 'Send',
          style: IconButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size(48, 48)),
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.send_rounded),
        ),
      ],
    );
  }
}
