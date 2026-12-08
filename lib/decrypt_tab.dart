import 'dart:typed_data';
import 'dart:js_interop';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'block_cipher.dart';
import 'image_crypto.dart';
import 'ui_helpers.dart';

class DecryptTab extends StatefulWidget {
  final Uint8List? lastFile;
  const DecryptTab({super.key, this.lastFile});

  @override
  State<DecryptTab> createState() => _DecryptTabState();
}

class _DecryptTabState extends State<DecryptTab>
    with AutomaticKeepAliveClientMixin {
  final keyC = TextEditingController();
  Uint8List? file;
  String label = '';
  FileInfo? info;
  Uint8List? resultPng;
  bool busy = false, picking = false;

  @override
  bool get wantKeepAlive => true;

  void load(Uint8List bytes, String name) {
    try {
      final i = readInfo(bytes);
      setState(() {
        file = bytes;
        info = i;
        label = name;
        resultPng = null;
        picking = false;
      });
    } on FormatException catch (e) {
      setState(() => picking = false);
      toast(context, e.message);
    }
  }

  Future<void> pick() async {
    if (kIsWeb) {
      final input = web.HTMLInputElement()
        ..type = 'file'
        ..accept = '.benc,application/octet-stream';

      input.onChange.listen((_) {
        final files = input.files;
        if (files == null || files.length == 0) return;
        final picked = files.item(0)!;
        setState(() => picking = true);

        final reader = web.FileReader();
        reader.readAsArrayBuffer(picked);
        reader.onLoadEnd.listen((_) {
          final buffer = reader.result as JSArrayBuffer?;
          if (!mounted) return;
          if (buffer == null) {
            setState(() => picking = false);
            return;
          }
          load(buffer.toDart.asUint8List(), picked.name);
        });
      });

      input.click();
      return;
    }

    setState(() => picking = true);
    final r = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (!mounted) return;
    final f = r?.files.single;
    if (f == null || f.bytes == null) {
      setState(() => picking = false);
      return;
    }
    load(f.bytes!, f.name);
  }

  Future<void> run() async {
    if (file == null) return toast(context, 'Pilih file .benc dulu.');
    try {
      final key = keyFromText(keyC.text);
      setState(() => busy = true);
      await Future.delayed(const Duration(milliseconds: 60));
      final out = decryptImage(file!, key);
      if (!mounted) return;
      setState(() {
        resultPng = out;
        busy = false;
      });
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, 'Gagal: $e');
      }
    }
  }

  @override
  void dispose() {
    keyC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        uploadBox(
          context: context,
          onTap: pick,
          isLoading: picking,
          hasFile: info != null,
          emptyIcon: Icons.upload_file_outlined,
          emptyTitle: 'Upload File .benc',
          emptySubtitle: 'Klik kotak ini untuk memilih file .benc',
          filledContent: info == null
              ? null
              : Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 36,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Mode: ${info!.cbc ? 'CBC' : 'ECB'} • Ukuran ${info!.width} × ${info!.height} px',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        if (widget.lastFile != null) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  load(widget.lastFile!, 'hasil enkripsi terakhir'),
              icon: const Icon(Icons.history),
              label: const Text('Pakai hasil enkripsi terakhir'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        keyField(keyC),
        FilledButton.icon(
          onPressed: busy ? null : run,
          icon: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_open),
          label: const Text('Dekripsi'),
        ),
        if (resultPng != null) ...[
          const SizedBox(height: 20),
          resultBox(
            context: context,
            title: 'Hasil Dekripsi',
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    resultPng!,
                    height: 240,
                    cacheWidth: 450,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => saveBytes(
                    context,
                    'gambar_hasil_dekripsi.png',
                    resultPng!,
                  ),
                  icon: const Icon(Icons.save),
                  label: const Text('Simpan gambar'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Jika gambar tampak acak, kunci yang dimasukkan salah.',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}