import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:x509/x509.dart' as x509;

/// A user-installed CA certificate that extends the app's TLS trust store.
class CustomCaCertificate {
  const CustomCaCertificate({
    required this.name,
    required this.pem,
    required this.addedAt,
    required this.fingerprint,
    this.subject,
    this.notBefore,
    this.notAfter,
  });

  static const String pemBegin = '-----BEGIN CERTIFICATE-----';
  static const String pemEnd = '-----END CERTIFICATE-----';

  /// Display name, defaulting to the certificate's common name or file name.
  final String name;

  /// Normalized PEM text holding every certificate the user imported.
  final String pem;

  /// Milliseconds since the Unix epoch when the certificate was added.
  final int addedAt;

  /// SHA-256 fingerprint of the first certificate's DER bytes, lowercase hex.
  final String fingerprint;

  /// Subject distinguished name of the first certificate.
  final String? subject;

  /// Validity bounds of the first certificate, in milliseconds since the epoch.
  final int? notBefore;
  final int? notAfter;

  bool get isExpired =>
      notAfter != null && DateTime.now().millisecondsSinceEpoch > notAfter!;

  /// Parses and validates [pem], then builds a certificate entry.
  ///
  /// [name] defaults to the certificate's common name. Throws [FormatException]
  /// when [pem] does not contain a valid X.509 certificate.
  factory CustomCaCertificate.fromPem({
    String? name,
    required String pem,
    required int addedAt,
  }) {
    final parsed = parseCustomCaPem(pem);
    final primary = parsed.first;
    return CustomCaCertificate(
      name: name?.trim().isNotEmpty == true
          ? name!.trim()
          : (primary.commonName ?? 'CA'),
      pem: parsed.map((certificate) => certificate.pem).join(),
      addedAt: addedAt,
      fingerprint: primary.fingerprint,
      subject: primary.subject,
      notBefore: primary.notBefore,
      notAfter: primary.notAfter,
    );
  }

  factory CustomCaCertificate.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final pem = json['pem'];
    if (name is! String || name.isEmpty || pem is! String || pem.isEmpty) {
      throw const FormatException('Invalid custom CA certificate entry');
    }
    final fingerprint = json['fingerprint'];
    return CustomCaCertificate(
      name: name,
      pem: pem,
      addedAt: (json['addedAt'] as num?)?.toInt() ?? 0,
      fingerprint: fingerprint is String && fingerprint.isNotEmpty
          ? fingerprint
          : parseCustomCaPem(pem).first.fingerprint,
      subject: json['subject'] is String ? json['subject'] as String : null,
      notBefore: (json['notBefore'] as num?)?.toInt(),
      notAfter: (json['notAfter'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'pem': pem,
    'addedAt': addedAt,
    'fingerprint': fingerprint,
    if (subject != null) 'subject': subject,
    if (notBefore != null) 'notBefore': notBefore,
    if (notAfter != null) 'notAfter': notAfter,
  };
}

/// One X.509 certificate extracted from PEM text.
class ParsedPemCertificate {
  ParsedPemCertificate._(this.der, this.pem, x509.X509Certificate certificate)
    : fingerprint = sha256.convert(der).toString(),
      subject = certificate.tbsCertificate.subject?.toString(),
      commonName = _commonName(certificate),
      notBefore =
          certificate.tbsCertificate.validity?.notBefore.millisecondsSinceEpoch,
      notAfter =
          certificate.tbsCertificate.validity?.notAfter.millisecondsSinceEpoch;

  /// DER encoded certificate bytes.
  final Uint8List der;

  /// Normalized PEM text of this certificate.
  final String pem;

  /// SHA-256 fingerprint of [der], lowercase hex.
  final String fingerprint;

  /// Subject distinguished name.
  final String? subject;

  /// Common name (CN) attribute of the subject.
  final String? commonName;

  /// Validity bounds in milliseconds since the Unix epoch.
  final int? notBefore;
  final int? notAfter;

  static String? _commonName(x509.X509Certificate certificate) {
    final name = certificate.tbsCertificate.subject;
    if (name == null) return null;
    for (final rdn in name.names) {
      for (final entry in rdn.entries) {
        final oid = entry.key;
        if (oid == null) continue;
        final nodes = oid.nodes;
        if (nodes.length == 4 &&
            nodes[0] == 2 &&
            nodes[1] == 5 &&
            nodes[2] == 4 &&
            nodes[3] == 3) {
          final value = entry.value;
          if (value != null) return value.toString();
        }
      }
    }
    return null;
  }
}

/// Extracts every certificate block from [input] and validates it as X.509.
///
/// Throws [FormatException] when the text holds no certificate or any block
/// is malformed.
List<ParsedPemCertificate> parseCustomCaPem(String input) {
  final certificates = <ParsedPemCertificate>[];
  var cursor = 0;
  while (true) {
    final begin = input.indexOf(CustomCaCertificate.pemBegin, cursor);
    if (begin < 0) break;
    final bodyStart = begin + CustomCaCertificate.pemBegin.length;
    final end = input.indexOf(CustomCaCertificate.pemEnd, bodyStart);
    if (end < 0) {
      throw const FormatException('PEM certificate is missing its end marker');
    }
    final body = input.substring(bodyStart, end).replaceAll(RegExp(r'\s+'), '');
    if (body.isEmpty) {
      throw const FormatException('PEM certificate is empty');
    }
    final Uint8List der;
    try {
      der = base64Decode(body);
    } on FormatException {
      throw const FormatException('PEM certificate is not valid base64');
    }
    final pem = _encodePem(der);
    try {
      final parsed = x509
          .parsePem(pem)
          .whereType<x509.X509Certificate>()
          .toList(growable: false);
      if (parsed.isEmpty) {
        throw const FormatException('Not an X.509 certificate');
      }
      certificates.add(ParsedPemCertificate._(der, pem, parsed.first));
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Not a valid X.509 certificate');
    }
    cursor = end + CustomCaCertificate.pemEnd.length;
  }
  if (certificates.isEmpty) {
    throw const FormatException('No PEM certificate found');
  }
  return certificates;
}

/// DER bytes of every certificate block in [input].
List<Uint8List> parseCustomCaDer(String input) => parseCustomCaPem(
  input,
).map((certificate) => certificate.der).toList(growable: false);

String _encodePem(Uint8List der) {
  final base64Text = base64.encode(der);
  final buffer = StringBuffer(CustomCaCertificate.pemBegin)..writeln();
  for (var offset = 0; offset < base64Text.length; offset += 64) {
    final end = offset + 64 < base64Text.length
        ? offset + 64
        : base64Text.length;
    buffer.writeln(base64Text.substring(offset, end));
  }
  buffer.writeln(CustomCaCertificate.pemEnd);
  return buffer.toString();
}
