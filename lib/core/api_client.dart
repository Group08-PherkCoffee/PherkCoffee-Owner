import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiError implements Exception {
  const ApiError(
    this.message, {
    this.code,
    this.status = 0,
    this.fields = const {},
  });

  final String message;
  final String? code;
  final int status;
  final Map<String, String> fields;

  @override
  String toString() => message;
}

String apiErrorMessage(
  Object? error, {
  String fallback = 'Something went wrong. Try again.',
}) {
  if (error is! ApiError) return fallback;
  if (error.code == 'INVALID_CREDENTIALS') {
    return 'Email or password is incorrect.';
  }
  return switch (error.status) {
    401 => 'Your session ended. Sign in again.',
    403 => 'You do not have permission for this café. Choose another café or check your access.',
    >= 500 => 'The server could not complete the request. Try again.',
    _ => error.message,
  };
}

class ApiClient {
  ApiClient(this.baseUri, {this.token, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final Uri baseUri;
  String? token;
  void Function()? onSessionExpired;
  final http.Client _http;

  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, null, query);

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) => _send('POST', path, body);

  Future<Map<String, dynamic>> put(String path, Map<String, Object?> body) =>
      _send('PUT', path, body);

  Future<Map<String, dynamic>> patch(String path, Map<String, Object?> body) =>
      _send('PATCH', path, body);

  Future<void> delete(String path) async {
    await _send('DELETE', path);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
    Map<String, String>? query,
  ]) async {
    final session = token;
    final uri = baseUri.replace(
      path: [
        ...baseUri.pathSegments.where((part) => part.isNotEmpty),
        ...path.split('/').where((part) => part.isNotEmpty),
      ].join('/'),
      queryParameters: query,
    );
    final request = http.Request(method, uri);
    if (session != null && session.isNotEmpty) {
      request.headers['authorization'] = 'Bearer $session';
    }
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const ApiError('The server took too long to respond. Try again.');
    } on http.ClientException {
      throw const ApiError(
        'Could not reach the API. Check your connection and try again.',
      );
    }
    if (response.statusCode == 401 && session != null && token == session) {
      token = null;
      onSessionExpired?.call();
    }
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final Map<String, dynamic> data;
    try {
      data = response.body.isEmpty
          ? const {}
          : jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError(
        'The server returned an unreadable response.',
        status: response.statusCode,
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return data;

    final error = data['error'];
    final fields = error is Map ? error['fields'] : null;
    throw ApiError(
      error is Map && error['message'] is String
          ? error['message'] as String
          : 'The request could not be completed.',
      code: error is Map ? error['code'] as String? : null,
      status: response.statusCode,
      fields: fields is Map
          ? fields.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const {},
    );
  }
}
