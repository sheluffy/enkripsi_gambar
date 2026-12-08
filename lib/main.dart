import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'dart:js_interop';
import 'block_cipher.dart';
import 'image_crypto.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF3B5BDB),
      useMaterial3: true,
    ),
    home: const HomePage(),
  );
}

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

/// Kotak area upload & pratinjau yang langsung bisa diklik
Widget uploadBox({
  required BuildContext context,
  required VoidCallback onTap,
  required bool hasFile,
  required IconData emptyIcon,
  required String emptyTitle,
  required String emptySubtitle,
  Widget? filledContent,
}) {
  final cs = Theme.of(context).colorScheme;
  return InkWell(
    onTap: onTap,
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
      child: hasFile && filledContent != null
          ? filledContent
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(emptyIcon, size: 40, color: cs.primary),
                const SizedBox(height: 8),
                Text(
                  emptyTitle,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  emptySubtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
    ),
  );
}

/// Kotak berbingkai untuk menampilkan hasil enkripsi / dekripsi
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
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Uint8List? lastFile;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        bottom: const TabBar(
          tabs: [
            Tab(icon: Icon(Icons.lock), text: 'Enkripsi'),
            Tab(icon: Icon(Icons.lock_open), text: 'Dekripsi'),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          EncryptTab(onDone: (f) => setState(() => lastFile = f)),
          DecryptTab(lastFile: lastFile),
        ],
      ),
    ),
  );
}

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
  bool cbc = true, busy = false;
  EncResult? res;

  @override
  bool get wantKeepAlive => true;

  Future<void> pick() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final f = r?.files.single;
    if (f == null || f.bytes == null) return;
    setState(() {
      original = f.bytes;
      fullName = f.name;
      name = f.name.split('.').first;
      res = null;
    });
  }

  void pickCamera() {
    if (!kIsWeb) {
      pick();
      return;
    }
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*'
      ..setAttribute('capture', 'environment');

    input.onChange.listen((_) {
      final files = input.files;
      if (files == null || files.length == 0) return;
      final file = files.item(0)!;
      final reader = web.FileReader();
      reader.readAsArrayBuffer(file);
      reader.onLoadEnd.listen((_) {
        final buffer = reader.result as JSArrayBuffer?;
        if (buffer == null || !mounted) return;
        final bytes = buffer.toDart.asUint8List();
        setState(() {
          original = bytes;
          fullName = file.name.isNotEmpty ? file.name : 'foto_kamera.jpg';
          name = fullName.split('.').first;
          res = null;
        });
      });
    });

    input.click();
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
      if (mounted) setState(() => busy = false);
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) setState(() => busy = false);
      if (mounted) toast(context, 'Gagal: $e');
    }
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
          onPressed: pickCamera,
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
      });
    } on FormatException catch (e) {
      toast(context, e.message);
    }
  }

  Future<void> pick() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    final f = r?.files.single;
    if (f == null || f.bytes == null) return;
    load(f.bytes!, f.name);
  }

  void run() {
    if (file == null) return toast(context, 'Pilih file .benc dulu.');
    try {
      final key = keyFromText(keyC.text);
      setState(() => resultPng = decryptImage(file!, key));
    } on FormatException catch (e) {
      toast(context, e.message);
    } catch (e) {
      toast(context, 'Gagal: $e');
    }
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
                            style: Theme.of(context).textTheme.titleSmall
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
          onPressed: run,
          icon: const Icon(Icons.lock_open),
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