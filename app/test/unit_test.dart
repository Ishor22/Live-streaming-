import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:livestream/core/api.dart';
import 'package:livestream/core/live_room.dart';
import 'package:livestream/core/models.dart';
import 'package:livestream/router.dart';

import 'fake.dart';

void main() {
  test('compactCount shortens large numbers', () {
    expect([950, 1000, 2500, 8200, 999999, 1200000].map(compactCount), ['950', '1K', '2.5K', '8.2K', '1M', '1.2M']);
  });

  test('protected pages send guests to login and remember the page', () {
    expect(redirectFor(Uri.parse('/broadcast'), signedIn: false), '/login?from=%2Fbroadcast');
    expect(redirectFor(Uri.parse('/broadcast'), signedIn: true), isNull);
    expect(redirectFor(Uri.parse('/live/abc'), signedIn: false), isNull, reason: 'guests can watch');
    expect(redirectFor(Uri.parse('livestream://live/abc'), signedIn: false), '/live/abc');
    expect(redirectFor(Uri.parse('livestream://elsewhere/x'), signedIn: false), '/');
  });

  test('an expired access token is refreshed once for concurrent requests', () async {
    var refreshes = 0;
    final tokens = MemoryTokens((access: 'old', refresh: 'r1'));
    final api = ApiClient(
      'http://x',
      tokens,
      client: MockClient((r) async {
        if (r.url.path == '/api/auth/refresh') {
          refreshes++;
          return json({'accessToken': 'new', 'refreshToken': 'r2'});
        }
        return r.headers['authorization'] == 'Bearer new'
            ? json({'ok': true})
            : json({
                'error': {'code': 'token_expired', 'message': 'expired'},
              }, 401);
      }),
    );
    final results = await Future.wait([api.get('/me'), api.get('/me'), api.get('/me')]);
    expect(results.every((r) => r['ok'] == true), isTrue);
    expect(refreshes, 1);
    expect(tokens.tokens?.refresh, 'r2');
  });

  test('a rejected refresh ends the session, a network failure does not', () async {
    for (final refreshStatus in [401, 500]) {
      var lost = false;
      final tokens = MemoryTokens((access: 'old', refresh: 'r1'));
      final api = ApiClient(
        'http://x',
        tokens,
        client: MockClient(
          (r) async => r.url.path == '/api/auth/refresh'
              ? json({}, refreshStatus)
              : json({
                  'error': {'code': 'token_expired', 'message': 'expired'},
                }, 401),
        ),
      )..onSessionLost = () => lost = true;
      await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
      expect(lost, refreshStatus == 401);
      expect(tokens.tokens == null, refreshStatus == 401);
    }
  });

  test('server events update comments and likes, and ending is final', () {
    final live = LiveRoom(fakeApi(), 's', isHost: false);
    addTearDown(live.dispose);
    void event(Json e) => live.handleEvent(utf8.encode(jsonEncode(e)));
    Json comment(int id) => {
      'type': 'comment',
      'comment': {'id': id, 'body': 'hi $id', 'user': user('u', 'U')},
    };

    event(comment(2));
    event(comment(1));
    event(comment(2));
    expect(live.comments.map((c) => c.id), [1, 2]);
    event({'type': 'comment_deleted', 'id': 1});
    expect(live.comments.map((c) => c.id), [2]);
    event({'type': 'likes', 'likeCount': 10});
    event({'type': 'likes', 'likeCount': 7});
    expect(live.likeCount, 10);
    live.handleEvent([1, 2, 3]); // malformed input is ignored
    event({'type': 'ended'});
    expect(live.state, LiveState.ended);
  });
}
