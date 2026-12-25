import 'dart:convert';
import 'dart:typed_data';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const _server = 'https://erp.example.test';
const _method = 'frappe.utils.print_format.download_pdf';
const _args = {'doctype': 'Salary Slip', 'name': 'SLIP-1'};

/// Answers the sign-in calls, then whatever [download] says.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.download);
  final ResponseBody Function(RequestOptions) download;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    Map<String, List<String>> headers([Map<String, List<String>>? extra]) => {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          ...?extra,
        };
    if (options.path == '/api/method/login') {
      return ResponseBody.fromString(jsonEncode({'full_name': 'HR'}), 200,
          headers: headers({
            'set-cookie': ['sid=abc; Path=/']
          }));
    }
    if (options.path == '/api/method/frappe.auth.get_logged_user') {
      return ResponseBody.fromString(jsonEncode({'message': 'hr'}), 200,
          headers: headers());
    }
    return download(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<(FrappeClient, _Adapter)> _client(
    ResponseBody Function(RequestOptions) download,
    {bool signIn = true}) async {
  final adapter = _Adapter(download);
  final client = FrappeClient(
      baseUrl: _server,
      apiKey: '',
      apiSecret: '',
      dio: Dio(BaseOptions(baseUrl: _server))..httpClientAdapter = adapter);
  addTearDown(client.close);
  if (signIn) await client.login(username: 'hr', password: 'x');
  return (client, adapter);
}

Matcher _fails(ApiFailureKind kind) => throwsA(
    isA<ApiException>().having((error) => error.kind, 'kind', kind));

void main() {
  test('returns the bytes from the signed-in server with its session', () async {
    final (client, adapter) =
        await _client((_) => ResponseBody.fromBytes([37, 80, 68, 70], 200));
    expect(await client.downloadBytes(_method, _args), [37, 80, 68, 70]);
    final request = adapter.requests.last;
    expect(request.uri.host, 'erp.example.test');
    expect(request.uri.path, '/api/method/$_method');
    expect(request.uri.queryParameters, _args);
    expect(request.headers['cookie'], contains('sid=abc'));
    expect(request.followRedirects, isFalse);
  });

  test('is refused without a session and never leaves the device', () async {
    final (client, adapter) = await _client(
        (_) => ResponseBody.fromBytes([1], 200),
        signIn: false);
    await expectLater(client.downloadBytes(_method, _args),
        _fails(ApiFailureKind.unauthenticated));
    expect(adapter.requests, isEmpty);
  });

  test('a method name that could leave the API path is refused', () async {
    final (client, adapter) =
        await _client((_) => ResponseBody.fromBytes([1], 200));
    final before = adapter.requests.length;
    for (final method in [
      'https://other.example/x',
      '../../private/files/a.pdf',
      'a.b?c=1',
    ]) {
      await expectLater(client.downloadBytes(method, const {}),
          throwsA(isA<ApiException>()));
    }
    expect(adapter.requests, hasLength(before));
  });

  test('a body over the limit is aborted', () async {
    final chunk = Uint8List(1024 * 1024);
    final (client, _) = await _client((_) => ResponseBody(
        Stream.fromIterable(List.filled(
            FrappeClient.maxFileDownloadBytes ~/ chunk.length + 1, chunk)),
        200));
    await expectLater(client.downloadBytes(_method, _args),
        _fails(ApiFailureKind.responseTooLarge));
  });

  test('a refusal stays a refusal', () async {
    final (client, _) =
        await _client((_) => ResponseBody.fromString('denied', 403));
    await expectLater(client.downloadBytes(_method, _args),
        _fails(ApiFailureKind.forbidden));
  });
}
