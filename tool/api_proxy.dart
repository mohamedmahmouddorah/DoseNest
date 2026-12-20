import 'dart:async';
import 'dart:io';

/// Local development proxy for Flutter web.
///
/// The deployed Dose Nest API does not send Access-Control-Allow-Origin, so a
/// browser on localhost cannot call it directly with the X-API-KEY header.
/// This proxy adds CORS headers and forwards every request to the real API.
/// It never stores or replaces the API key — the app still sends it.
const int proxyPort = 8090;
const String defaultApiBase = 'https://dose-nest-api.cloider.app';

const Set<String> _skipRequestHeaders = <String>{
  'host',
  'connection',
  'content-length',
  'transfer-encoding',
  'accept-encoding',
  'origin',
  'referer',
  'sec-fetch-mode',
  'sec-fetch-site',
  'sec-fetch-dest',
};

const Set<String> _skipResponseHeaders = <String>{
  'connection',
  'content-length',
  'transfer-encoding',
  'access-control-allow-origin',
  'access-control-allow-headers',
  'access-control-allow-methods',
};

Future<void> main(List<String> args) async {
  final apiBase = _option(args, 'base') ??
      Platform.environment['DOSE_NEST_BASE_URL'] ??
      defaultApiBase;

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, proxyPort);
  stderr.writeln('DoseNest API proxy: http://localhost:$proxyPort -> $apiBase');

  await for (final request in server) {
    unawaited(_handle(request, apiBase));
  }
}

String? _option(List<String> args, String name) {
  final prefix = '--$name=';
  for (final arg in args) {
    if (arg.startsWith(prefix)) return arg.substring(prefix.length);
  }
  return null;
}

void _applyCors(HttpRequest request, HttpResponse response) {
  final origin = request.headers.value('origin') ?? '*';
  response.headers.set('Access-Control-Allow-Origin', origin);
  response.headers.add('Vary', 'Origin');
  response.headers.set(
    'Access-Control-Allow-Headers',
    'X-API-KEY, Content-Type, Accept',
  );
  response.headers.set(
    'Access-Control-Allow-Methods',
    'GET, POST, PUT, DELETE, OPTIONS',
  );
  response.headers.set('Access-Control-Max-Age', '600');
}

Future<void> _handle(HttpRequest request, String apiBase) async {
  _applyCors(request, request.response);

  if (request.method == 'OPTIONS') {
    request.response.statusCode = 204;
    await request.response.close();
    return;
  }

  final base = Uri.parse(apiBase);
  final target = base.replace(
    path: request.uri.path,
    query: request.uri.query.isEmpty ? null : request.uri.query,
  );

  final client = HttpClient();
  var closed = false;

  try {
    final upstream = await client.openUrl(request.method, target);
    request.headers.forEach((name, values) {
      if (!_skipRequestHeaders.contains(name.toLowerCase())) {
        upstream.headers.add(name, values);
      }
    });
    upstream.headers.set('accept-encoding', 'identity');
    if (request.headers.contentLength >= 0) {
      upstream.contentLength = request.headers.contentLength;
    }

    await request.cast<List<int>>().pipe(upstream);
    final upstreamResponse = await upstream.close();

    request.response.statusCode = upstreamResponse.statusCode;
    upstreamResponse.headers.forEach((name, values) {
      if (!_skipResponseHeaders.contains(name.toLowerCase())) {
        request.response.headers.add(name, values);
      }
    });

    await upstreamResponse.cast<List<int>>().pipe(request.response);
    closed = true;
  } catch (error) {
    request.response.statusCode = 502;
    request.response.headers.set(
      'content-type',
      'application/json; charset=utf-8',
    );
    request.response.write(
      '{"success":false,"message":"Proxy error: ${_escape(error.toString())}"}',
    );
    await request.response.close();
    closed = true;
  } finally {
    client.close();
    if (!closed) await request.response.close();
  }
}

String _escape(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll('"', '\\"')
    .replaceAll('\n', ' ')
    .replaceAll('\r', ' ');
