import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan file',
      fileName: name,
      bytes: bytes,
    );
    if (path == null) return;
    if (!(Platform.isAndroid || Platform.isIOS))
      await File(path).writeAsBytes(bytes);
    if (context.mounted) toast(context, 'Tersimpan: $name');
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

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Uint8List? lastFile; // hasil enkripsi terakhir, bisa langsung didekripsi

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Enkripsi Gambar'),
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
      name = f.name.split('.').first;
      res = null;
    });
  }

  Future<void> run() async {
    if (original == null) return toast(context, 'Pilih gambar dulu.');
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
        FilledButton.icon(
          onPressed: pick,
          icon: const Icon(Icons.image),
          label: const Text('Pilih gambar'),
        ),
        if (original != null) ...[
          const SizedBox(height: 6),
          Image.memory(original!, height: 200, fit: BoxFit.contain),
        ],
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('ECB')),
            ButtonSegment(value: true, label: Text('CBC')),
          ],
          selected: {cbc},
          onSelectionChanged: (s) => setState(() => cbc = s.first),
        ),
        const SizedBox(height: 4),
        Text(
          cbc
              ? 'CBC: blok yang sama menghasilkan cipherteks berbeda, pola gambar hilang (IV acak).'
              : 'ECB: blok yang sama menghasilkan cipherteks sama, pola gambar masih terlihat.',
          style: Theme.of(context).textTheme.bodySmall,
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
          const SizedBox(height: 16),
          const Text('Hasil enkripsi (cipherteks digambar sebagai piksel)'),
          const SizedBox(height: 6),
          Image.memory(
            res!.previewPng,
            height: 200,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => saveBytes(context, '$name.benc', res!.file),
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
          const SizedBox(height: 4),
          Text(
            'Untuk dekripsi, gunakan file .benc (pratinjau PNG hanya gambar).',
            style: Theme.of(context).textTheme.bodySmall,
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
        FilledButton.icon(
          onPressed: pick,
          icon: const Icon(Icons.folder_open),
          label: const Text('Pilih file .benc'),
        ),
        if (widget.lastFile != null)
          TextButton.icon(
            onPressed: () => load(widget.lastFile!, 'hasil enkripsi terakhir'),
            icon: const Icon(Icons.history),
            label: const Text('Pakai hasil enkripsi terakhir'),
          ),
        if (info != null) ...[
          const SizedBox(height: 8),
          Text(
            'File: $label\nMode: ${info!.cbc ? 'CBC' : 'ECB'}, ukuran gambar ${info!.width} x ${info!.height}',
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
          const SizedBox(height: 16),
          const Text('Hasil dekripsi'),
          const SizedBox(height: 6),
          Image.memory(resultPng!, height: 240, fit: BoxFit.contain),
          const SizedBox(height: 4),
          Text(
            'Jika gambar tampak acak, kunci yang dimasukkan salah.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () =>
                  saveBytes(context, 'gambar_hasil_dekripsi.png', resultPng!),
              icon: const Icon(Icons.save),
              label: const Text('Simpan gambar'),
            ),
          ),
        ],
      ],
    );
  }
}
