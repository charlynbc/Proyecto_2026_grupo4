import 'dart:convert';
import 'dart:typed_data';

/// Un PNG cuadrado de [size] píxeles de un solo color, armado a mano (sin
/// `dart:io` ni dependencias, así que sirve también en la web). Los datos de
/// prueba lo usan para tener imágenes que cargan sin red ni assets y que se
/// distinguen a simple vista.
Uint8List solidColorPng(int red, int green, int blue, {int size = 8}) {
  // Cada fila: el byte de filtro (0) y los tres bytes de cada píxel.
  final raw = BytesBuilder();
  for (var y = 0; y < size; y++) {
    raw.addByte(0);
    for (var x = 0; x < size; x++) {
      raw.add([red, green, blue]);
    }
  }
  final data = raw.toBytes();

  // zlib con un único bloque sin comprimir (alcanza para imágenes chicas).
  final zlib = BytesBuilder()
    ..add([0x78, 0x01, 0x01])
    ..add(_u16le(data.length))
    ..add(_u16le(~data.length & 0xFFFF))
    ..add(data)
    ..add(_u32be(_adler32(data)));

  final header = ByteData(13)
    ..setUint32(0, size)
    ..setUint32(4, size)
    ..setUint8(8, 8) // 8 bits por canal
    ..setUint8(9, 2); // RGB
  return (BytesBuilder()
        ..add([137, 80, 78, 71, 13, 10, 26, 10])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', zlib.toBytes()))
        ..add(_chunk('IEND', const [])))
      .toBytes();
}

/// [solidColorPng] como URL `data:`.
String solidColorPngDataUrl(int red, int green, int blue, {int size = 8}) =>
    'data:image/png;base64,'
    '${base64Encode(solidColorPng(red, green, blue, size: size))}';

Uint8List _chunk(String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  return (BytesBuilder()
        ..add(_u32be(data.length))
        ..add(typeBytes)
        ..add(data)
        ..add(_u32be(_crc32([...typeBytes, ...data]))))
      .toBytes();
}

Uint8List _u16le(int value) =>
    Uint8List(2)..buffer.asByteData().setUint16(0, value, Endian.little);

Uint8List _u32be(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value);

int _adler32(List<int> bytes) {
  var a = 1;
  var b = 0;
  for (final byte in bytes) {
    a = (a + byte) % 65521;
    b = (b + a) % 65521;
  }
  return (b << 16) | a;
}

final List<int> _crcTable = List.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
