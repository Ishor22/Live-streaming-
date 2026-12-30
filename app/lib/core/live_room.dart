import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' hide Session;

import 'api.dart';
import 'models.dart';

enum LiveState { connecting, connected, reconnecting, disconnected, ended }

/// One LiveKit room plus its comments and likes, used by viewers and the host.
/// Events come from the server; the app never publishes data itself.
class LiveRoom extends ChangeNotifier {
  LiveRoom(this.api, this.streamId, {required this.isHost});

  final ApiClient api;
  final String streamId;
  final bool isHost;

  final room = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
  final comments = <Comment>[];
  int likeCount = 0;
  LiveState state = LiveState.connecting;
  EventsListener<RoomEvent>? _listener;
  bool _disposed = false;

  String get _hostPrefix => 'host:';

  static const _wait = Duration(seconds: 25);
  static const _timeouts = Timeouts(
    connection: _wait,
    debounce: Duration(milliseconds: 20),
    publish: _wait,
    subscribe: _wait,
    peerConnection: _wait,
    iceRestart: _wait,
  );

  RemoteParticipant? get hostParticipant {
    for (final p in room.remoteParticipants.values) {
      if (p.identity.startsWith(_hostPrefix)) return p;
    }
    return null;
  }

  VideoTrack? get hostVideo {
    for (final pub in hostParticipant?.videoTrackPublications ?? const []) {
      final track = pub.track;
      if (pub.subscribed && !pub.muted && track is VideoTrack) return track;
    }
    return null;
  }

  /// People watching, not counting the host.
  int get viewers {
    final others = room.remoteParticipants.values.where((p) => !p.identity.startsWith(_hostPrefix)).length;
    return isHost ? others : others + 1;
  }

  Future<void> connect(String url, String token) async {
    _setState(LiveState.connecting);
    if (_listener == null) {
      _listener = room.createListener();
      _listener!
        ..on<DataReceivedEvent>(_onData)
        ..on<RoomReconnectingEvent>((_) => _setState(LiveState.reconnecting))
        ..on<RoomResumingEvent>((_) => _setState(LiveState.reconnecting))
        ..on<RoomReconnectedEvent>((_) {
          _setState(LiveState.connected);
          loadComments(); // fill any gap
        })
        ..on<RoomDisconnectedEvent>((e) {
          if (state == LiveState.ended) return;
          final over = e.reason == DisconnectReason.roomDeleted || e.reason == DisconnectReason.participantRemoved;
          _setState(over ? LiveState.ended : LiveState.disconnected);
        });
      room.addListener(_notify);
    }
    // The SDK's 10 s default is tight for slow mobile networks and older phones.
    await room.connect(url, token, connectOptions: const ConnectOptions(timeouts: _timeouts));
    _setState(LiveState.connected);
    await loadComments();
  }

  Future<void> loadComments() async {
    try {
      final after = comments.isEmpty ? 0 : comments.last.id;
      final data = await api.get('/streams/$streamId/comments?after=$after');
      for (final c in listOf(data['comments'], Comment.fromJson)) {
        add(c);
      }
    } on ApiException {
      // Live events still arrive; history is retried on reconnect.
    }
  }

  void add(Comment comment) {
    if (comments.any((c) => c.id == comment.id)) return;
    comments.add(comment);
    comments.sort((a, b) => a.id.compareTo(b.id));
    if (comments.length > 200) comments.removeRange(0, comments.length - 200);
    _notify();
  }

  Future<void> send(String text) async {
    final data = await api.post('/streams/$streamId/comments', {'body': text});
    add(Comment.fromJson(data['comment'] as Json));
  }

  void _onData(DataReceivedEvent event) {
    // Only trust server messages: they carry no sender.
    if (event.participant != null || event.topic != 'events') return;
    handleEvent(event.data);
  }

  @visibleForTesting
  void handleEvent(List<int> bytes) {
    try {
      final message = jsonDecode(utf8.decode(bytes)) as Json;
      switch (message['type']) {
        case 'comment':
          add(Comment.fromJson(message['comment'] as Json));
        case 'comment_deleted':
          comments.removeWhere((c) => c.id == (message['id'] as num).toInt());
          _notify();
        case 'likes':
          final next = (message['likeCount'] as num).toInt();
          if (next > likeCount) likeCount = next;
          _notify();
        case 'ended':
          _setState(LiveState.ended);
      }
    } catch (e) {
      debugPrint('ignored room event: $e');
    }
  }

  void setEnded() => _setState(LiveState.ended);

  void _setState(LiveState next) {
    if (state == LiveState.ended) return;
    state = next;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    room.removeListener(_notify);
    final listener = _listener;
    () async {
      await listener?.dispose();
      if (room.connectionState != ConnectionState.disconnected) await room.disconnect();
      await room.dispose();
    }().ignore();
    super.dispose();
  }
}
