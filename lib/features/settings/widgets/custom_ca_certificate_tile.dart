import 'package:flutter/material.dart';

import '../../../core/models/custom_ca_certificate.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/app_font_weights.dart';

/// Formats a lowercase hex fingerprint as `AB:CD:EF:...`.
String formatCertificateFingerprint(String fingerprint) {
  final normalized = fingerprint.replaceAll(':', '').toUpperCase();
  final buffer = StringBuffer();
  for (var i = 0; i < normalized.length; i += 2) {
    if (i > 0) buffer.write(':');
    final end = i + 2 < normalized.length ? i + 2 : normalized.length;
    buffer.write(normalized.substring(i, end));
  }
  return buffer.toString();
}

String formatCertificateDate(int millisecondsSinceEpoch) {
  final date = DateTime.fromMillisecondsSinceEpoch(
    millisecondsSinceEpoch,
  ).toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}

/// A row describing one installed custom CA certificate.
class CustomCaCertificateTile extends StatelessWidget {
  const CustomCaCertificateTile({
    super.key,
    required this.certificate,
    required this.onRemove,
  });

  final CustomCaCertificate certificate;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final expired = certificate.isExpired;
    final subject = certificate.subject;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              expired ? Lucide.ShieldAlert : Lucide.Shield,
              size: 18,
              color: expired ? cs.error : cs.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        certificate.name,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: AppFontWeights.semibold,
                          color: cs.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (expired)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: cs.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          l10n.customCaExpired,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.error,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                      ),
                  ],
                ),
                if (subject != null && subject.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subject,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withValues(alpha: 0.6),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'SHA-256 ${formatCertificateFingerprint(certificate.fingerprint)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurface.withValues(alpha: 0.5),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (certificate.notAfter != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    l10n.customCaValidUntil(
                      formatCertificateDate(certificate.notAfter!),
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: l10n.customCaRemove,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Lucide.Trash2, size: 16, color: cs.error),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmRemoveCustomCaCertificate(
  BuildContext context,
  CustomCaCertificate certificate,
) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.customCaRemoveTitle),
      content: Text(l10n.customCaRemoveMessage(certificate.name)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.homePageCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          child: Text(l10n.customCaRemove),
        ),
      ],
    ),
  );
  return result == true;
}
