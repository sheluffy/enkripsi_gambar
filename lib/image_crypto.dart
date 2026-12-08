import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'block_cipher.dart';

const _magic = [0x42, 0x43, 0x49, 0x4D]; // "BCIM"
const headerLen = 21; // magic(4) + mode(1) + lebar(4) + tinggi(4) + IV(8)
const maxSide = 256; // gambar diperkecil agar proses cepat

class EncResult {
  final Uint8List file; // isi file .benc (header + cipherteks)
  final Uint8List previewPng; // cipherteks digambar sebagai piksel
  EncResult(this.file, this.previewPng);
}

class FileInfo {
  final bool cbc;
  final int width, height;
  FileInfo(this.cbc, this.width, this.height);
}

Uint8List _png(Uint8List rgb, int w, int h) {
  final im = img.Image(width: w, height: h);
  var p = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final r = p < rgb.length ? rgb[p] : 0;
      final g = p + 1 < rgb.length ? rgb[p + 1] : 0;
      final b = p + 2 < rgb.length ? rgb[p + 2] : 0;
      im.setPixelRgb(x, y, r, g, b);
      p += 3;
    }
  }
  return Uint8List.fromList(img.encodePng(im));
}

EncResult encryptImage(Uint8List bytes, Uint8List key, bool cbc) {
  var im = img.decodeImage(bytes);
  if (im == null) throw const FormatException('Gambar tidak dapat dibaca.');
  if (im.width > maxSide) im = img.copyResize(im, width: maxSide);
  final w = im.width, h = im.height;

  final raw = Uint8List(w * h * 3);
  var p = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final px = im.getPixel(x, y);
      raw[p++] = px.r.toInt();
      raw[p++] = px.g.toInt();
      raw[p++] = px.b.toInt();
    }
  }

  final cipher = BlockCipher(key);
  final padded = padZero(raw);
  final iv = cbc ? randomBytes(blockSize) : Uint8List(blockSize);
  final c = cbc ? cipher.cbcEncrypt(padded, iv) : cipher.ecbEncrypt(padded);

  final hd = ByteData(8)
    ..setUint32(0, w)
    ..setUint32(4, h);
  final bb = BytesBuilder()
    ..add(_magic)
    ..addByte(cbc ? 1 : 0)
    ..add(hd.buffer.asUint8List())
    ..add(iv)
    ..add(c);

  final prevH = (c.length / (3 * w)).ceil();
  return EncResult(bb.toBytes(), _png(c, w, prevH));
}

FileInfo readInfo(Uint8List f) {
  if (f.length < headerLen)
    throw const FormatException('Bukan file .benc yang valid.');
  for (var i = 0; i < 4; i++) {
    if (f[i] != _magic[i])
      throw const FormatException('Bukan file .benc yang valid.');
  }
  final bd = ByteData.sublistView(f);
  final w = bd.getUint32(5), h = bd.getUint32(9);
  final body = f.length - headerLen;
  if (w == 0 ||
      h == 0 ||
      w > 4096 ||
      h > 4096 ||
      body % blockSize != 0 ||
      body < w * h * 3) {
    throw const FormatException('File .benc rusak.');
  }
  return FileInfo(f[4] == 1, w, h);
}

/// Mengembalikan PNG hasil dekripsi. Kunci salah menghasilkan gambar acak.
Uint8List decryptImage(Uint8List f, Uint8List key) {
  final info = readInfo(f);
  final iv = Uint8List.fromList(f.sublist(13, 21));
  final body = Uint8List.fromList(f.sublist(headerLen));
  final cipher = BlockCipher(key);
  final plain = info.cbc
      ? cipher.cbcDecrypt(body, iv)
      : cipher.ecbDecrypt(body);
  return _png(plain, info.width, info.height);
}
