import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/custom_ca_certificate.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';

/// Lets the user import a CA certificate from a file or pasted PEM text.
class CustomCaImportDialog extends StatefulWidget {
  const CustomCaImportDialog({super.key});

  static Future<CustomCaCertificate?> show(BuildContext context) {
    return showDialog<CustomCaCertificate>(
      context: context,
      builder: (_) => const CustomCaImportDialog(),
    );
  }

  @override
  State<CustomCaImportDialog> createState() => _CustomCaImportDialogState();
}

class _CustomCaImportDialogState extends State<CustomCaImportDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      var bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (!mounted) return;
      if (bytes == null) {
        setState(() => _error = l10n.customCaFileReadFailed);
        return;
      }
      setState(() {
        _controller.text = utf8.decode(bytes!, allowMalformed: true).trim();
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l10n.customCaFileReadFailed);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final pem = _controller.text.trim();
    if (pem.isEmpty) {
      setState(() => _error = l10n.customCaInvalidPem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final settings = context.read<SettingsProvider>();
    try {
      final certificate = await settings.addCustomCaCertificate(pem: pem);
      if (!mounted) return;
      Navigator.of(context).pop(certificate);
    } on FormatException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.customCaInvalidPem;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message == 'custom_ca_duplicate'
            ? l10n.customCaDuplicate
            : error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(l10n.customCaImportTitle),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.customCaImportHint,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _pickFile,
                icon: const Icon(Lucide.FileUp, size: 16),
                label: Text(l10n.customCaPickFile),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _controller,
              minLines: 6,
              maxLines: 10,
              enabled: !_busy,
              style: const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(
                hintText: CustomCaCertificate.pemBegin,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: cs.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.homePageCancel),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: Text(l10n.customCaImportConfirm),
        ),
      ],
    );
  }
}
