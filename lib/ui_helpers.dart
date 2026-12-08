import 'dart:io';
import 'dart:typed_data';
import 'dart:js_interop';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<void> saveBytes(
  BuildContext context,
  String name,
  Uint8List bytes,
) async {
  try {
    if (kIsWeb) {
      final blob = web.Blob([bytes.toJS].toJS);
      final url = web.URL.createObjectURL(blob);
      final anchor = web.HTMLAnchorElement()
        ..href = url
        ..download = name;
      anchor.click();
      web.URL.revokeObjectURL(url);
      if (context.mounted) toast(context, 'Mengunduh: $name');
    } else {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Simpan file',
        fileName: name,
        bytes: bytes,
      );
      if (path == null) return;
      if (!(Platform.isAndroid || Platform.isIOS)) {
        await File(path).writeAsBytes(bytes);
      }
      if (context.mounted) toast(context, 'Tersimpan: $name');
    }
  } catch (e) {
    if (context.mounted) toast(context, 'Gagal menyimpan: $e');
  }
}

Widget keyField(TextEditingController c) => TextField(
      controller: c,
      maxLength: 8,
      decoration: const InputDecoration(
        labelText: 'Kunci (tepat 8 karakter = 64 bit)',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.key),
      ),
    );

Widget uploadBox({
  required BuildContext context,
  required VoidCallback? onTap,
  required bool hasFile,
  required IconData emptyIcon,
  required String emptyTitle,
  required String emptySubtitle,
  bool isLoading = false,
  Widget? filledContent,
}) {
  final cs = Theme.of(context).colorScheme;
  return InkWell(
    onTap: isLoading ? null : onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hasFile
            ? cs.surfaceContainerHighest.withValues(alpha: 0.4)
            : cs.primaryContainer.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasFile ? cs.outline : cs.primary.withValues(alpha: 0.6),
          width: 1.5,
        ),
      ),
      child: isLoading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Memuat file...'),
                ],
              ),
            )
          : hasFile && filledContent != null
              ? filledContent
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(emptyIcon, size: 40, color: cs.primary),
                    const SizedBox(height: 8),
                    Text(
                      emptyTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      emptySubtitle,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
    ),
  );
}

Widget resultBox({
  required BuildContext context,
  required String title,
  required Widget child,
}) {
  final cs = Theme.of(context).colorScheme;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: cs.outline, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}