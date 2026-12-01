import 'dart:async';

import 'package:http/http.dart' as http;

import 'auth_service.dart';

/// Google wouldn't take the token, or there is none without the user (they
/// signed out, or Google ended a test user's access after 7 days).
class GoogleNotAuthorized implements Exception {
  const GoogleNotAuthorized();

  @override
  String toString() => 'GoogleNotAuthorized';
}

/// An HTTP client for a Google API that adds the user's access token for
/// [scope] ([AuthService.accessToken]) to every request. After a 401 it
/// drops the token and retries once with a fresh one (m3-design §6.7).
class GoogleAuthClient extends http.BaseClient {
  GoogleAuthClient(
    this._auth, {
    required this.scope,
    http.Client? inner,
    this.timeout = const Duration(seconds: 60),
  }) : _inner = inner ?? http.Client();

  final AuthService _auth;
  final http.Client _inner;
  final String scope;

  /// Until the response's headers arrive.
  final Duration timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // The body is kept so the request can be sent again after a 401. Record
    // files are small and resumable uploads send one chunk per request.
    final body = await request.finalize().toBytes();
    final first = await _sendWithToken(request, body);
    if (first.response.statusCode != 401) return first.response;
    await first.response.stream.drain<void>();
    await _auth.clearToken(first.token);
    final second = await _sendWithToken(request, body);
    if (second.response.statusCode == 401) {
      await second.response.stream.drain<void>();
      throw const GoogleNotAuthorized();
    }
    return second.response;
  }

  Future<({String token, http.StreamedResponse response})> _sendWithToken(
    http.BaseRequest original,
    List<int> body,
  ) async {
    final token = await _auth.accessToken(scope);
    if (token == null) throw const GoogleNotAuthorized();
    final request = http.Request(original.method, original.url)
      ..followRedirects = original.followRedirects
      ..maxRedirects = original.maxRedirects
      ..persistentConnection = original.persistentConnection
      ..headers.addAll(original.headers)
      ..headers['authorization'] = 'Bearer $token'
      ..bodyBytes = body;
    final response = await _inner.send(request).timeout(timeout);
    return (token: token, response: response);
  }

  @override
  void close() => _inner.close();
}
