import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/models/custom_ca_certificate.dart';
import 'package:Kelivo/core/services/network/custom_ca_trust.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/custom_ca_fixtures.dart';

void main() {
  tearDown(() => CustomCaTrust.apply(const []));

  test('context stays null when no certificate is configured', () {
    CustomCaTrust.apply(const []);
    expect(CustomCaTrust.context, isNull);
  });

  test('uses additional CA certificates for TLS connections', () async {
    final server = await _startServer();
    addTearDown(() => server.close(force: true));

    CustomCaTrust.apply([
      CustomCaCertificate.fromPem(pem: testCaPem, addedAt: 0),
    ]);
    final context = CustomCaTrust.context;
    expect(context, isNotNull);

    expect(await _fetch(server.port, context), 'ok');
  });

  test('the default trust store rejects the test CA', () async {
    final server = await _startServer();
    addTearDown(() => server.close(force: true));

    await expectLater(
      _fetch(server.port, null),
      throwsA(isA<HandshakeException>()),
    );
  });

  test('rebuilds the context only when the certificate set changes', () {
    final certificate = CustomCaCertificate.fromPem(pem: testCaPem, addedAt: 0);
    CustomCaTrust.apply([certificate]);
    final first = CustomCaTrust.context;
    CustomCaTrust.apply([certificate]);
    expect(identical(CustomCaTrust.context, first), isTrue);
    CustomCaTrust.apply(const []);
    expect(CustomCaTrust.context, isNull);
  });
}

Future<HttpServer> _startServer() async {
  final context = SecurityContext()
    ..useCertificateChainBytes(utf8.encode(testServerCertPem))
    ..usePrivateKeyBytes(utf8.encode(testServerKeyPem));
  final server = await HttpServer.bindSecure(
    InternetAddress.loopbackIPv4,
    0,
    context,
  );
  server.listen((request) {
    request.response
      ..write('ok')
      ..close();
  });
  return server;
}

Future<String> _fetch(int port, SecurityContext? context) async {
  final client = HttpClient(context: context);
  try {
    final request = await client.getUrl(Uri.parse('https://localhost:$port/'));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    expect(response.statusCode, 200);
    return body;
  } finally {
    client.close(force: true);
  }
}
