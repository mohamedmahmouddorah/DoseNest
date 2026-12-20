import 'dart:io';

import 'package:dosenest/api/api_client.dart';
import 'package:dosenest/api/api_config.dart';
import 'package:dosenest/api/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('GET sends app key and returns the data envelope', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.headers['X-API-KEY'], ApiConfig.appApiKey);
      expect(request.url.queryParameters['page'], '2');
      return http.Response(
        '{"success":true,"message":"ok","data":{"items":[1,2]}}',
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    final data = await ApiClient(client: client).request(
      'GET',
      '/api/dose-logs',
      queryParameters: <String, String>{'page': '2'},
    );

    expect(data, isA<Map<String, dynamic>>());
    expect((data as Map<String, dynamic>)['items'], <dynamic>[1, 2]);
  });

  test('422 field errors are mapped to ApiException', () async {
    final client = MockClient((request) async {
      return http.Response(
        '{"success":false,"message":"Validation failed",'
        '"errors":{"name":["Name is required."]}}',
        422,
      );
    });

    try {
      await ApiClient(client: client).request(
        'POST',
        '/api/medications',
        body: <String, dynamic>{'name': ''},
      );
      fail('Expected ApiException');
    } on ApiException catch (error) {
      expect(error.statusCode, 422);
      expect(error.isValidation, isTrue);
      expect(error.firstFieldError, 'Name is required.');
    }
  });

  test('mutations are never blindly retried', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      throw const SocketException('offline');
    });

    await expectLater(
      ApiClient(client: client).request(
        'POST',
        '/api/medications',
        body: <String, dynamic>{'name': 'A'},
      ),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);
  });

  test('browser connection failures map to a 503 ApiException', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      throw http.ClientException('Connection refused');
    });

    await expectLater(
      ApiClient(client: client).request('GET', '/api/boxes'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          503,
        ),
      ),
    );
    // Initial attempt plus ApiConfig.maxRetries retries for idempotent GETs.
    expect(calls, 1 + ApiConfig.maxRetries);
  });

  test('browser connection failures are not retried for mutations', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      throw http.ClientException('Connection refused');
    });

    await expectLater(
      ApiClient(client: client).request(
        'POST',
        '/api/medications',
        body: <String, dynamic>{'name': 'A'},
      ),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);
  });
}
