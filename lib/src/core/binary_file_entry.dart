import 'dart:io';

import 'package:t_binary/src/core/internal.dart';
import 'package:t_binary/src/core/t_compress.dart';
import 'package:t_binary/t_binary.dart';

class BinaryFileEntry {
  String name;
  int size;
  int offset;
  String? filePath;
  bool isCompressed;
  int compressedSize;

  BinaryFileEntry({
    required this.name,
    required this.size,
    required this.offset,
    this.compressedSize = 0,
    this.filePath,
    this.isCompressed = false,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'size': size,
    'offset': offset,
    'isCompressed': isCompressed,
    'compressedSize': compressedSize,
  };

  factory BinaryFileEntry.fromJson(
    Map<String, dynamic> json, {
    String? filepath,
  }) => BinaryFileEntry(
    name: json['name'],
    size: json['size'],
    offset: json['offset'],
    filePath: filepath,
    compressedSize: json.getInt(['compressedSize'], def: 0),
    isCompressed: json.getBool(['isCompressed'], def: false),
  );
  @override
  String toString() {
    return 'name: $name - isCompressed: $isCompressed - size: $size\n';
  }

  /// Read file data by entry index with streaming
  Future<void> extract(String outpath, {OnTBProgress? onProgress}) async {
    if (filePath == null) {
      throw Exception('[filePath]: `$filePath` is Null!');
    }
    final raf = await File(filePath!).open();
    await raf.setPosition(offset); // compressed data start

    // Open output file for writing
    final outFile = File(outpath);
    // final outFile = File(isCompressed ? '$outpath-compressed' : outpath);

    final outName = outpath.split(Platform.pathSeparator).last;

    if (isCompressed) {
      // DeCompressing
      final outSink = outFile.openWrite();

      final decoder = ZLibDecoder();
      final sink = decoder.startChunkedConversion(
        IOSinkWrapper(outSink, (written) {}),
      );

      const chunkSize = 1024 * 1024; // 1MB
      int read = 0;
      final fileSize = size;

      while (read < fileSize) {
        final remaining = fileSize - read;
        final toRead = remaining > chunkSize ? chunkSize : remaining;
        // final chunk = raf.readSync(toRead);
        final chunk = await raf.read(toRead);
        // await outRaf.writeFrom(chunk); // write to output file
        sink.add(chunk);
        read += toRead;
        // Optional: print progress
        onProgress?.call(read, fileSize, "$outName: DeCompressing...");
      }
      await raf.close();
      await outSink.close();

      // decompress

      // await decompressLargeFile(
      //   outFile.path,
      //   outFile.path.replaceAll('-compressed', ''),
      //   onProgress: onProgress,
      // );
      // await outFile.delete();
    } else {
      // ---- Raw Copy ----
      final outRaf = await outFile.open(mode: FileMode.write);
      const chunkSize = 1024 * 1024; // 1MB
      int read = 0;
      final fileSize = size;

      while (read < fileSize) {
        final remaining = fileSize - read;
        final toRead = remaining > chunkSize ? chunkSize : remaining;
        final chunk = raf.readSync(toRead);
        await outRaf.writeFrom(chunk); // write to output file
        read += toRead;
        // Optional: print progress
        onProgress?.call(read, fileSize, "$outName: Extracting...");
      }
      await raf.close();
      await outRaf.close();
    }
  }
}
