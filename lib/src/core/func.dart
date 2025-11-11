import 'dart:typed_data';

Uint8List intToBytes(int value) {
  final bytes = ByteData(4);
  bytes.setUint32(0, value, Endian.big);
  return bytes.buffer.asUint8List();
}

Uint8List intToBytes64(int value) {
  final bytes = Uint8List(8);
  final bd = ByteData.sublistView(bytes);
  bd.setUint64(0, value, Endian.big);
  return bytes;
}

int bytesToInt(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  return bd.getUint32(0, Endian.big);
}

int bytesToInt64(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  return bd.getUint64(0, Endian.big);
}
