import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Ukuran blok = 8 byte (64 bit). Panjang kunci = panjang blok (sesuai materi).
const int blockSize = 8;

/// Kunci harus tepat 8 byte (8 karakter ASCII).
Uint8List keyFromText(String s) {
  final b = utf8.encode(s);
  if (b.length != blockSize) {
    throw const FormatException('Kunci harus tepat 8 karakter (64 bit), sama dengan ukuran blok.');
  }
  return Uint8List.fromList(b);
}

Uint8List randomBytes(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
}

/// Padding bit 0 sampai kelipatan ukuran blok.
Uint8List padZero(Uint8List d) {
  final rem = d.length % blockSize;
  if (rem == 0) return d;
  final o = Uint8List(d.length + blockSize - rem);
  o.setRange(0, d.length, d);
  return o;
}

/// Fungsi enkripsi sederhana dari materi:
/// E(P,K) = geser wrapping 1 bit ke kiri dari (P XOR K).
class BlockCipher {
  final Uint8List key;
  BlockCipher(this.key) {
    if (key.length != blockSize) throw ArgumentError('Kunci harus $blockSize byte');
  }

  Uint8List encryptBlock(Uint8List p, [int off = 0]) {
    final x = Uint8List(blockSize);
    for (var i = 0; i < blockSize; i++) {
      x[i] = p[off + i] ^ key[i];
    }
    final o = Uint8List(blockSize);
    for (var i = 0; i < blockSize; i++) {
      o[i] = ((x[i] << 1) | (x[(i + 1) % blockSize] >> 7)) & 0xFF;
    }
    return o;
  }

  Uint8List decryptBlock(Uint8List c, [int off = 0]) {
    final x = Uint8List(blockSize);
    for (var i = 0; i < blockSize; i++) {
      x[i] = ((c[off + i] >> 1) | (c[off + (i + blockSize - 1) % blockSize] << 7)) & 0xFF;
    }
    for (var i = 0; i < blockSize; i++) {
      x[i] ^= key[i];
    }
    return x;
  }

  // ECB: Ci = E(Pi)
  Uint8List ecbEncrypt(Uint8List data) {
    final out = Uint8List(data.length);
    for (var o = 0; o < data.length; o += blockSize) {
      out.setRange(o, o + blockSize, encryptBlock(data, o));
    }
    return out;
  }

  Uint8List ecbDecrypt(Uint8List data) {
    final out = Uint8List(data.length);
    for (var o = 0; o < data.length; o += blockSize) {
      out.setRange(o, o + blockSize, decryptBlock(data, o));
    }
    return out;
  }

  // CBC: Ci = E(Pi XOR C(i-1)), C0 = IV
  Uint8List cbcEncrypt(Uint8List data, Uint8List iv) {
    final out = Uint8List(data.length);
    var prev = Uint8List.fromList(iv);
    final tmp = Uint8List(blockSize);
    for (var o = 0; o < data.length; o += blockSize) {
      for (var i = 0; i < blockSize; i++) {
        tmp[i] = data[o + i] ^ prev[i];
      }
      prev = encryptBlock(tmp);
      out.setRange(o, o + blockSize, prev);
    }
    return out;
  }

  Uint8List cbcDecrypt(Uint8List data, Uint8List iv) {
    final out = Uint8List(data.length);
    var prev = Uint8List.fromList(iv);
    for (var o = 0; o < data.length; o += blockSize) {
      final d = decryptBlock(data, o);
      for (var i = 0; i < blockSize; i++) {
        out[o + i] = d[i] ^ prev[i];
      }
      prev = Uint8List.fromList(data.sublist(o, o + blockSize));
    }
    return out;
  }

  // CFB 8-bit: antrian 8 byte diisi IV; keystream = byte paling kiri E(antrian).
  Uint8List cfb8Encrypt(Uint8List data, Uint8List iv) {
    final q = Uint8List.fromList(iv);
    final out = Uint8List(data.length);
    for (var i = 0; i < data.length; i++) {
      final c = data[i] ^ encryptBlock(q)[0];
      out[i] = c;
      for (var j = 0; j < blockSize - 1; j++) {
        q[j] = q[j + 1];
      }
      q[blockSize - 1] = c;
    }
    return out;
  }

  Uint8List cfb8Decrypt(Uint8List data, Uint8List iv) {
    final q = Uint8List.fromList(iv);
    final out = Uint8List(data.length);
    for (var i = 0; i < data.length; i++) {
      final c = data[i];
      out[i] = c ^ encryptBlock(q)[0];
      for (var j = 0; j < blockSize - 1; j++) {
        q[j] = q[j + 1];
      }
      q[blockSize - 1] = c;
    }
    return out;
  }
}
