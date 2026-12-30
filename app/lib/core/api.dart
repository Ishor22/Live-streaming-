import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;

  bool get needsLogin => status == 401;

  @override
  String toString() => message;
}

abstract class TokenStore {
  Future<({String access, String refresh})?> read();
  Future<void> write(String access, String refresh);
  Future<void> clear();
}

/// JSON client for the backend. Refreshes the access token once on expiry.
class ApiClient {
  ApiClient(this.baseUrl, this.store, {http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  final TokenStore store;
  final http.Client _http;

  /// Called when the session can no longer be refreshed.
  void Function()? onSessionLost;

  Future<bool>? _refreshing;

  /// Turns a server-relative media path into a full URL.
  String? media(String? path) => path == null ? null : '$baseUrl$path';

  Future<Json> get(String path) => _send('GET', path);
  Future<Json> post(String path, [Json? body]) => _send('POST', path, body ?? {});
  Future<Json> put(String path, [Json? body]) => _send('PUT', path, body ?? {});
  Future<Json> patch(String path, Json body) => _send('PATCH', path, body);
  Future<Json> delete(String path, [Json? body]) => _send('DELETE', path, body);

  Future<Json> _send(String method, String path, [Json? body, bool retried = false]) async {
    final tokens = await store.read();
    final request = http.Request(method, Uri.parse('$baseUrl/api$path'));
    if (tokens != null) request.headers['authorization'] = 'Bearer ${tokens.access}';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(const Duration(seconds: 20)));
    } on TimeoutException {
      throw ApiException(0, 'timeout', 'The server took too long to answer. Check your connection.');
    } catch (_) {
      throw ApiException(0, 'offline', 'No connection. Check your internet and try again.');
    }

    Json data = {};
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
    } catch (_) {
      // Non-JSON error pages are reported by status below.
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return data;

    final error = data['error'] as Json?;
    final failure = ApiException(
      response.statusCode,
      error?['code'] as String? ?? 'http_${response.statusCode}',
      error?['message'] as String? ?? 'Something went wrong. Please try again.',
    );
    if (failure.code == 'token_expired' && !retried && await _refresh()) {
      return _send(method, path, body, true);
    }
    if (tokens != null && (failure.code == 'account_gone' || failure.code == 'suspended')) await _drop();
    throw failure;
  }

  /// Concurrent requests share one refresh so a rotated token is used only once.
  Future<bool> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    final tokens = await store.read();
    if (tokens == null) return false;
    final http.Response res;
    try {
      res = await _http
          .post(
            Uri.parse('$baseUrl/api/auth/refresh'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'refreshToken': tokens.refresh}),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      return false; // offline: keep the session and let the request fail
    }
    if (res.statusCode == 200) {
      final j = jsonDecode(res.body) as Json;
      await store.write(j['accessToken'] as String, j['refreshToken'] as String);
      return true;
    }
    if (res.statusCode == 401 || res.statusCode == 403) await _drop();
    return false;
  }

  Future<void> _drop() async {
    await store.clear();
    onSessionLost?.call();
  }
}
