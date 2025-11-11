// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:io';

import 'package:t_binary/src/core/internal.dart';
import 'package:t_binary/src/core/t_compress.dart';
import 'package:t_binary/t_binary.dart';

class BFileEntry {
  final File file;
  final bool isCompress;
  BFileEntry({required this.file, this.isCompress = false});
  String get getName => file.path.split(Platform.pathSeparator).last;
  int get getSize => file.lengthSync();
  DateTime get getDate => file.statSync().modified;
}

class BinaryFileEntry {
  String name;
  int size;
  int offset;
  String? filePath;
  bool isCompressed;
  int compressedSize;
  DateTime? date;

  BinaryFileEntry({
    required this.name,
    required this.size,
    required this.offset,
    this.filePath,
    this.compressedSize = 0,
    this.date,
    this.isCompressed = false,
  });

  String get getSizeLabel => size.getSizeLabel();
  String get getCompressedSizeLabel => compressedSize.getSizeLabel();

  BinaryFileEntry copyWith({
    String? name,
    int? size,
    int? offset,
    String? filePath,
    bool? isCompressed,
    int? compressedSize,
    DateTime? date,
  }) {
    return BinaryFileEntry(
      name: name ?? this.name,
      size: size ?? this.size,
      offset: offset ?? this.offset,
      filePath: filePath ?? this.filePath,
      isCompressed: isCompressed ?? this.isCompressed,
      compressedSize: compressedSize ?? this.compressedSize,
      date: date ?? this.date,
    );
  }

  Map<String, dynamic> toMap() {
    final map = {
      'name': name,
      'size': size,
      'offset': offset,
      'isCompressed': isCompressed,
      'compressedSize': compressedSize,
    };
    if (date != null) {
      map['date'] = date!.millisecondsSinceEpoch;
    }
    return map;
  }

  factory BinaryFileEntry.formMap(
    Map<String, dynamic> map, {
    String? filepath,
  }) {
    final bin =
        BinaryFileEntry(
            name: map['name'],
            size: map['size'],
            offset: map['offset'],
          )
          ..filePath = filepath
          ..compressedSize = map.getInt(['compressedSize'], def: 0)
          ..isCompressed = map.getBool(['isCompressed'], def: false);
    if (map['date'] != null) {
      bin.date = DateTime.fromMillisecondsSinceEpoch(map['date'] as int);
    }
    return bin;
  }

  @override
  String toString() {
    return 'name: $name - isCompressed: $isCompressed - size: $size\n';
  }

  ///
  /// Extract file data by entry with streaming
  ///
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

  ///
  /// Extract Directory file data by entry with streaming
  ///
  Future<void> extractDirectory(
    Directory outDir, {
    OnTBProgress? onProgress,
  }) async {
    if (!outDir.existsSync()) {
      await outDir.create();
    }
    final raf = await File(filePath!).open();
    await raf.setPosition(offset); // compressed data start

    // Open output file for writing
    final outFile = File('${outDir.path}${Platform.pathSeparator}$name');
    // final outFile = File(isCompressed ? '$outpath-compressed' : outpath);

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
        onProgress?.call(read, fileSize, "$name: DeCompressing...");
      }
      await raf.close();
      await outSink.close();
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
        onProgress?.call(read, fileSize, "$name: Extracting...");
      }
      await raf.close();
      await outRaf.close();
    }
  }

  ///
  /// Delete Entry
  ///
  /// Return Deleted `Index`
  ///
  Future<int> deleteEntry({OnTBProgress? onProgress}) async {
    if (filePath == null) {
      throw Exception('[filePath]: `$filePath` is Null!');
    }
    final index = await TBinary.deleteEntry(
      filePath!,
      name,
      onProgress: onProgress,
    );
    return index;
  }
}
