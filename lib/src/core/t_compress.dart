import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:t_binary/t_binary.dart';

// Helper wrapper for IOSink so that startChunkedConversion works
class IOSinkWrapper implements Sink<List<int>> {
  final IOSink _sink;
  final void Function(int count) _onWrite;

  IOSinkWrapper(this._sink, this._onWrite);

  @override
  void add(List<int> data) {
    _sink.add(data);
    _onWrite(data.length);
  }

  @override
  void close() => _sink.close();
}

Future<void> compressLargeFile(
  String input,
  String output, {
  OnTBProgress? onProgress,
}) async {
  final inputFile = File(input);
  final totalSize = await inputFile.length();
  final inStream = inputFile.openRead();

  final outFile = File(output);
  final outName = outFile.path.split(Platform.pathSeparator).last;
  final outSink = outFile.openWrite();

  final encoder = ZLibEncoder();
  final chunkedSink = encoder.startChunkedConversion(outSink);

  int processed = 0;
  // const chunkSize = 1024 * 1024; // 1MB

  await for (final chunk in inStream) {
    processed += chunk.length;
    chunkedSink.add(chunk);

    // 🔹 Progress callback

    onProgress?.call(processed, totalSize, 'Compress $outName');
  }

  chunkedSink.close();
  await outSink.close();

  print('✅ Compressed: $output');
}

Future<void> decompressLargeFile(
  String input,
  String output, {
  OnTBProgress? onProgress,
}) async {
  final inputFile = File(input);
  final totalSize = await inputFile.length();
  final inStream = inputFile.openRead();

  final outFile = File(output);
  final outName = outFile.path.split(Platform.pathSeparator).last;
  final outSink = outFile.openWrite();

  final decoder = ZLibDecoder();
  final chunkedSink = decoder.startChunkedConversion(outSink);

  int processed = 0;

  await for (final chunk in inStream) {
    processed += chunk.length;
    chunkedSink.add(chunk);

    // 🔹 Progress callback
    onProgress?.call(processed, totalSize, 'Decompress $outName');
  }

  chunkedSink.close();
  await outSink.close();

  print('✅ Decompressed: $output');
}

Future<void> decompressFile(String input, String output) async {
  final data = await File(input).readAsBytes();
  final decompressed = ZLibDecoder().convert(data);
  await File(output).writeAsBytes(decompressed);
  print('Decompressed saved: $output');
}

Future<void> compressAndDeCompressText() async {
  final data = utf8.encode('Hello ZLib compression test!');

  // 🔹 Compress
  final compressed = ZLibEncoder().convert(data);
  print(compressed);
  print('Compressed length: ${compressed.length}');

  // 🔹 Decompress
  final decompressed = ZLibDecoder().convert(compressed);
  print('Decompressed: ${utf8.decode(decompressed)}');
}
