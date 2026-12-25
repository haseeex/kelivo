import 'dart:convert';

import 'package:Kelivo/core/models/custom_ca_certificate.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/custom_ca_fixtures.dart';

void main() {
  test('parses a PEM certificate into display metadata', () {
    final certificate = CustomCaCertificate.fromPem(
      pem: testCaPem,
      addedAt: 1700000000000,
    );

    expect(certificate.name, 'Kelivo Test CA');
    expect(certificate.fingerprint, hasLength(64));
    expect(certificate.fingerprint, isNot(contains(':')));
    expect(certificate.subject, contains('Kelivo Test CA'));
    expect(certificate.notBefore, isNotNull);
    expect(certificate.notAfter, isNotNull);
    expect(certificate.notAfter! > certificate.notBefore!, isTrue);
    expect(certificate.isExpired, isFalse);
  });

  test('fingerprint is the sha256 of the DER bytes', () {
    final certificate = CustomCaCertificate.fromPem(pem: testCaPem, addedAt: 0);
    final der = parseCustomCaDer(testCaPem).single;
    expect(certificate.fingerprint, sha256.convert(der).toString());
  });

  test('normalizes PEM line endings and whitespace', () {
    final crlf = testCaPem.replaceAll('\n', '\r\n');
    final certificate = CustomCaCertificate.fromPem(pem: crlf, addedAt: 0);

    expect(
      certificate.fingerprint,
      CustomCaCertificate.fromPem(pem: testCaPem, addedAt: 0).fingerprint,
    );
    expect(certificate.pem, contains('-----BEGIN CERTIFICATE-----'));
    expect(certificate.pem, isNot(contains('\r')));
  });

  test('keeps every certificate of a multi-certificate PEM', () {
    final certificate = CustomCaCertificate.fromPem(
      pem: '$testCaPem\n$testServerCertPem',
      addedAt: 0,
    );

    expect(
      certificate.fingerprint,
      CustomCaCertificate.fromPem(pem: testCaPem, addedAt: 0).fingerprint,
    );
    expect(parseCustomCaDer(certificate.pem), hasLength(2));
  });

  test('uses the provided name when given', () {
    final certificate = CustomCaCertificate.fromPem(
      name: 'My CA',
      pem: testCaPem,
      addedAt: 0,
    );
    expect(certificate.name, 'My CA');
  });

  test('rejects text that is not a PEM certificate', () {
    for (final invalid in <String>[
      '',
      'not a certificate',
      '-----BEGIN CERTIFICATE-----\n-----END CERTIFICATE-----',
      '-----BEGIN CERTIFICATE-----\nMIID\n',
    ]) {
      expect(
        () => CustomCaCertificate.fromPem(pem: invalid, addedAt: 0),
        throwsFormatException,
        reason: 'input: $invalid',
      );
    }
  });

  test('rejects a PEM block whose body is not a certificate', () {
    final fake =
        '-----BEGIN CERTIFICATE-----\n'
        '${base64.encode(utf8.encode('hello'))}\n'
        '-----END CERTIFICATE-----\n';
    expect(
      () => CustomCaCertificate.fromPem(pem: fake, addedAt: 0),
      throwsFormatException,
    );
  });

  test('json round trip preserves the certificate', () {
    final certificate = CustomCaCertificate.fromPem(
      pem: testCaPem,
      addedAt: 123,
    );
    final restored = CustomCaCertificate.fromJson(
      jsonDecode(jsonEncode(certificate.toJson())) as Map<String, dynamic>,
    );

    expect(restored.name, certificate.name);
    expect(restored.pem, certificate.pem);
    expect(restored.fingerprint, certificate.fingerprint);
    expect(restored.addedAt, 123);
    expect(restored.subject, certificate.subject);
    expect(restored.notBefore, certificate.notBefore);
    expect(restored.notAfter, certificate.notAfter);
  });

  test('fromJson rejects entries missing the PEM text', () {
    expect(
      () => CustomCaCertificate.fromJson(const {'name': 'x'}),
      throwsFormatException,
    );
  });
}
