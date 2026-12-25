import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/network/custom_ca_trust.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/business_test_harness.dart';
import '../../support/custom_ca_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    CustomCaTrust.apply(const []);
    HttpOverrides.global = null;
  });

  test('installs, persists and removes custom CA certificates', () async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.customCaCertificates, isEmpty);

    final certificate = await settings.addCustomCaCertificate(pem: testCaPem);
    expect(settings.customCaCertificates, hasLength(1));
    expect(
      settings.customCaCertificates.single.fingerprint,
      certificate.fingerprint,
    );
    expect(
      harness.preferences.getString('custom_ca_certificates_v1'),
      contains(certificate.fingerprint),
    );
    expect(CustomCaTrust.context, isNotNull);

    await expectLater(
      settings.addCustomCaCertificate(pem: testCaPem),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      settings.addCustomCaCertificate(pem: 'not a certificate'),
      throwsA(isA<FormatException>()),
    );
    expect(settings.customCaCertificates, hasLength(1));

    final reloaded = SettingsProvider(BusinessPreferences(harness.repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.customCaCertificates, hasLength(1));
    expect(
      reloaded.customCaCertificates.single.fingerprint,
      certificate.fingerprint,
    );

    await reloaded.removeCustomCaCertificate(certificate.fingerprint);
    expect(reloaded.customCaCertificates, isEmpty);
    final snapshot = await harness.repository.readSnapshot();
    expect(
      snapshot.preferences.containsKey('custom_ca_certificates_v1'),
      isFalse,
    );
    expect(CustomCaTrust.context, isNull);
  });

  test('clients created after an install trust the certificate', () async {
    final server = await _startCustomCaServer();
    addTearDown(() => server.close(force: true));
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;

    await settings.addCustomCaCertificate(pem: testCaPem);

    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(
      Uri.parse('https://localhost:${server.port}/'),
    );
    final response = await request.close();
    expect(response.statusCode, 200);
    expect(await response.transform(utf8.decoder).join(), 'ok');
  });

  test('ignores stored certificate data that cannot be decoded', () async {
    final harness = await createBusinessTestHarness(
      initial: const {'custom_ca_certificates_v1': 'not json'},
    );
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.customCaCertificates, isEmpty);
  });
}

Future<HttpServer> _startCustomCaServer() async {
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
