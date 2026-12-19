import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exception.dart';

/// Thin, reusable HTTP client for the Dose Nest API.
///
/// Only idempotent GET requests are retried on transient network failures.
class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers => <String, String>{
        'X-API-KEY': ApiConfig.appApiKey,
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Object? body,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path').replace(
      queryParameters: queryParameters,
    );
    final encodedBody = body == null ? null : jsonEncode(body);
    final verb = method.toUpperCase();
    var attempt = 0;

    while (true) {
      attempt++;
      try {
        final Future<http.Response> pending = switch (verb) {
          'GET' => _client.get(uri, headers: _headers),
          'POST' => _client.post(uri, headers: _headers, body: encodedBody),
          'PUT' => _client.put(uri, headers: _headers, body: encodedBody),
          'DELETE' => _client.delete(uri, headers: _headers),
          _ => throw ArgumentError('Unsupported HTTP method: $method'),
        };

        final response = await pending.timeout(ApiConfig.timeout);
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const ApiException(0, 'Unexpected response from server.');
        }

        final ok = response.statusCode >= 200 &&
            response.statusCode < 300 &&
            decoded['success'] == true;
        if (ok) return decoded['data'];

        throw ApiException(
          response.statusCode,
          decoded['message']?.toString() ?? 'Request failed.',
          _parseFieldErrors(decoded['errors']),
        );
      } on TimeoutException {
        if (_isRetryable(verb) && attempt <= ApiConfig.maxRetries) {
          await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
          continue;
        }
        throw const ApiException(408, 'Request timed out. Check your connection.');
      } on SocketException {
        if (_isRetryable(verb) && attempt <= ApiConfig.maxRetries) {
          await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
          continue;
        }
        throw const ApiException(503, 'Unable to reach the Dose Nest server.');
      } on http.ClientException {
        // Browsers surface connection failures (proxy not running, CORS
        // blocked, DNS failure) as ClientException instead of SocketException.
        if (_isRetryable(verb) && attempt <= ApiConfig.maxRetries) {
          await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
          continue;
        }
        throw const ApiException(503, 'Unable to reach the Dose Nest server.');
      } on FormatException {
        throw const ApiException(0, 'Invalid response from server.');
      }
    }
  }

  static bool _isRetryable(String verb) => verb == 'GET';

  static Map<String, List<String>> _parseFieldErrors(Object? raw) {
    if (raw is! Map<String, dynamic>) return const <String, List<String>>{};
    final result = <String, List<String>>{};
    raw.forEach((key, value) {
      if (value is List) {
        result[key] = value.map((e) => e.toString()).toList(growable: false);
      }
    });
    return result;
  }
}
