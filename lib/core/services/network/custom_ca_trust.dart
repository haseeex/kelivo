import 'dart:convert';
import 'dart:io';

import '../../models/custom_ca_certificate.dart';

/// Extends the platform trust store with user-installed CA certificates.
///
/// [context] is the TLS context shared by outbound HTTPS connections. It stays
/// null while no custom CA certificate is configured, so callers fall back to
/// the platform default context.
final class CustomCaTrust {
  CustomCaTrust._();

  static SecurityContext? _context;
  static String _signature = '';

  /// The context that trusts the configured CA certificates, or null when the
  /// platform default context should be used.
  static SecurityContext? get context => _context;

  /// Rebuilds the shared context when [certificates] changed.
  static void apply(List<CustomCaCertificate> certificates) {
    final signature = certificates
        .map((certificate) => certificate.fingerprint)
        .join('|');
    if (signature == _signature) return;
    _signature = signature;
    _context = certificates.isEmpty ? null : _build(certificates);
  }

  static SecurityContext? _build(List<CustomCaCertificate> certificates) {
    final context = SecurityContext(withTrustedRoots: true);
    var added = 0;
    for (final certificate in certificates) {
      try {
        if (Platform.isIOS) {
          // iOS accepts DER encoded certificates only, one per call.
          for (final der in parseCustomCaDer(certificate.pem)) {
            context.setTrustedCertificatesBytes(der);
            added++;
          }
        } else {
          context.setTrustedCertificatesBytes(utf8.encode(certificate.pem));
          added++;
        }
      } catch (_) {
        // A certificate the platform refuses to load must not invalidate the
        // certificates that did load.
      }
    }
    return added == 0 ? null : context;
  }
}
