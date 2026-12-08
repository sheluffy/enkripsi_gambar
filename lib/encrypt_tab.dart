import 'dart:typed_data';
import 'dart:js_interop';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'block_cipher.dart';
import 'image_crypto.dart';
import 'ui_helpers.dart';

class EncryptTab extends StatefulWidget {
  final void Function(Uint8List file) onDone;
  const EncryptTab({super.key, required this.onDone});

  @override
  State<EncryptTab> createState() => _EncryptTabState();
}

class _EncryptTabState extends State<EncryptTab>
    with AutomaticKeepAliveClientMixin {
  final keyC = TextEditingController();
  Uint8List? original;
  String name = 'gambar';
  String fullName = '';
  bool cbc = true, busy = false, picking = false;
  EncResult? res;

  @override
  bool get wantKeepAlive => true;

  void _pickWebFile({bool useCamera = false}) {
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*';
    if (useCamera) {
      input.setAttribute('capture', 'environment');
    }

    input.onChange.listen((_) {
      final files = input.files;
      if (files == null || files.length == 0) return;
      final file = files.item(0)!;
      setState(() => picking = true);

      final reader = web.FileReader();
      reader.readAsArrayBuffer(file);
      reader.onLoadEnd.listen((_) {
        final buffer = reader.result as JSArrayBuffer?;
        if (!mounted) return;
        if (buffer == null) {
          setState(() => picking = false);
          return;
        }
        final bytes = buffer.toDart.asUint8List();
        setState(() {
          original = bytes;
          fullName = file.name.isNotEmpty ? file.name : 'foto_kamera.jpg';
          name = fullName.split('.').first;
          res = null;
          picking = false;
        });
      });
    });

    input.click();
  }

  Future<void> pick() async {
    if (kIsWeb) {
      _pickWebFile(useCamera: false);
      return;
    }
    setState(() => picking = true);
    final r = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (!mounted) return;
    final f = r?.files.single;
    if (f == null || f.bytes == null) {
      setState(() => picking = false);
      return;
    }
    setState(() {
      original = f.bytes;
      fullName = f.name;
      name = f.name.split('.').first;
      res = null;
      picking = false;
    });
  }

  void pickCamera() {
    if (kIsWeb) {
      _pickWebFile(useCamera: true);
    } else {
      pick();
    }
  }

  Future<void> run() async {
    if (original == null) return toast(context, 'Pilih atau ambil gambar dulu.');
    try {
      final key = keyFromText(keyC.text);
      setState(() => busy = true);
      await Future.delayed(const Duration(milliseconds: 60));
      final r = encryptImage(original!, key, cbc);
      if (!mounted) return;
      setState(() {
        res = r;
        busy = false;
      });
      widget.onDone(r.file);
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
          hasFile: original != null,
          emptyIcon: Icons.add_photo_alternate_outlined,
          emptyTitle: 'Upload Gambar',
          emptySubtitle: 'Klik kotak ini untuk memilih gambar dari perangkat',
          filledContent: original == null
              ? null
              : Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        original!,
                        height: 180,
                        cacheWidth: 400, // Mencegah lag render foto resolusi besar
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$fullName (klik kotak untuk ganti)',
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: picking ? null : pickCamera,
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('Upload pakai kamera'),
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('ECB')),
            ButtonSegment(value: true, label: Text('CBC')),
          ],
          selected: {cbc},
          onSelectionChanged: (s) => setState(() => cbc = s.first),
        ),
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
              : const Icon(Icons.lock),
          label: const Text('Enkripsi'),
        ),
        if (res != null) ...[
          const SizedBox(height: 20),
          resultBox(
            context: context,
            title: 'Hasil Enkripsi',
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    res!.previewPng,
                    height: 200,
                    cacheWidth: 400,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          saveBytes(context, '$name.benc', res!.file),
                      icon: const Icon(Icons.save),
                      label: const Text('Simpan file .benc'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => saveBytes(
                        context,
                        '${name}_terenkripsi.png',
                        res!.previewPng,
                      ),
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Simpan pratinjau PNG'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Untuk dekripsi, gunakan file .benc (pratinjau PNG hanya gambar).',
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