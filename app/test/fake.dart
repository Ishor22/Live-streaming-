import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:livestream/core/api.dart';
import 'package:livestream/core/models.dart';

class MemoryTokens implements TokenStore {
  MemoryTokens([this.tokens]);
  ({String access, String refresh})? tokens;

  @override
  Future<({String access, String refresh})?> read() async => tokens;
  @override
  Future<void> write(String access, String refresh) async => tokens = (access: access, refresh: refresh);
  @override
  Future<void> clear() async => tokens = null;
}

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Json user(String id, String name, {bool live = false, int followers = 0, bool following = false}) => {
  'id': id,
  'username': name.toLowerCase().replaceAll(' ', ''),
  'displayName': name,
  'followers': followers,
  'following': 12,
  'likes': 18,
  'isFollowing': following,
  'liveStreamId': live ? 's-$id' : null,
  'liveViewers': live ? 12500 : null,
};

Json stream(String id, String title, String host, int viewers, {String status = 'live'}) => {
  'id': id,
  'title': title,
  'status': status,
  'viewerCount': viewers,
  'totalViews': viewers,
  'likeCount': 8200,
  'startedAt': '2026-12-01T10:00:00Z',
  'host': user('h$id', host),
};

/// An API with made-up rows, used only by tests.
ApiClient fakeApi({TokenStore? tokens, List<String>? calls}) {
  final streams = [
    stream('1', 'Good Vibes 💜', 'Sweet Girl', 2500),
    stream('2', 'Music Time 🎵', 'Rock Star', 1800),
    stream('3', 'Chill & Talk', 'Anita Thapa', 640),
    stream('4', 'Travel diary', 'Rohan Magar', 310),
  ];
  final people = ['Priya Sharma', 'Rohan Magar', 'Anita Thapa', 'Bikash Rai', 'Sita Gurung', 'Rajesh Khadka'];
  final client = MockClient((request) async {
    final path = request.url.path.replaceFirst('/api', '');
    calls?.add('${request.method} $path');
    if (path == '/auth/login') {
      return json({'accessToken': 'a', 'refreshToken': 'r', 'user': user('me', 'Ishor Karki', followers: 24)});
    }
    if (path.endsWith('/follow')) return json(user('u0', 'Priya Sharma', following: true));
    if (path == '/me') return json(user('me', 'Ishor Karki', followers: 24));
    if (path == '/streams') return json({'streams': streams});
    if (path == '/me/streams') {
      return json({
        'streams': [
          stream('5', 'Chill & Talk 😎', 'Ishor Karki', 3200, status: 'ended'),
          stream('6', 'Music Vibes 🎵', 'Ishor Karki', 1500, status: 'ended'),
        ],
      });
    }
    if (path == '/users') {
      return json({
        'users': [for (var i = 0; i < people.length; i++) user('u$i', people[i])],
      });
    }
    if (path == '/me/following') {
      return json({
        'users': [
          user('0', 'Sweet Girl', live: true, following: true),
          for (var i = 0; i < 4; i++) user('u$i', people[i], following: true),
        ],
      });
    }
    if (path == '/streams/1') return json({'stream': streams.first, 'isFollowing': false, 'liked': false});
    if (path == '/streams/2') return json({'stream': streams[1], 'isFollowing': false, 'liked': false});
    if (path == '/streams/2/token') {
      return json({
        'error': {'code': 'server_error', 'message': 'Video is down'},
      }, 500);
    }
    if (path == '/streams/1/token') return Completer<http.Response>().future; // stays on "Joining"
    return json({
      'error': {'code': 'not_found', 'message': 'Not found'},
    }, 404);
  });
  return ApiClient('http://test.local', tokens ?? MemoryTokens(), client: client);
}

Future<void> loadFont(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}
