// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:t_binary/src/core/binary_file_entry.dart';
import 'package:t_binary/src/core/t_binary_header.dart';

class TBinary {
  TBinaryHeader header;
  Uint8List? cover;
  List<BinaryFileEntry> fileList;
  String filePath;

  TBinary({
    required this.header,
    this.cover,
    required this.fileList,
    required this.filePath,
  });

  Future<void> saveCover(String outPath) async {
    if (cover == null) return;
    final file = File(outPath);
    await file.writeAsBytes(cover!);
  }

  /// Save large file using RandomAccessFile (streaming)
  static Future<void> writeBinary(
    String path, {
    required List<String> filePaths, // path of actual files}
    TBinaryHeader? header,
    Uint8List? cover,
    void Function(int loaded, int total, String message)? onProgress,
  }) async {
    int loaded = filePaths.length;
    int total = 0;
    onProgress?.call(loaded, total, "Preparing....");

    header ??= TBinaryHeader.defaultConfig();

    final raf = await File(path).open(mode: FileMode.write);

    // --- Write header ---
    final headerBytes = utf8.encode(jsonEncode(header.toMap()));
    raf.writeFromSync(_intToBytes(headerBytes.length));
    raf.writeFromSync(headerBytes);

    // --- Write cover ---
    if (cover != null) {
      raf.writeFromSync([1]); // cover exists
      raf.writeFromSync(_intToBytes(cover.length));
      raf.writeFromSync(cover);
    } else {
      raf.writeFromSync([0]); // no cover
    }

    // --- Placeholder for file list ---
    final fileListOffset = raf.positionSync(); // we will come back and write it
    raf.writeFromSync(_intToBytes(0)); // temp length = 0

    // --- Write file data ---
    List<BinaryFileEntry> entries = [];
    for (var filePath in filePaths) {
      // progres
      final name = filePath.split(Platform.pathSeparator).last;
      onProgress?.call(loaded, total, "[$name]: Adding....");

      final file = File(filePath);
      final fileSize = await file.length();
      // write file size first (4 bytes)
      raf.writeFromSync(_intToBytes(fileSize));

      // now get offset = start of actual file data
      final dataOffset = raf.positionSync();

      final fRaf = await file.open();
      const chunkSize = 1024 * 1024; // 1MB chunks
      int read = 0;
      while (read < fileSize) {
        final remaining = fileSize - read;
        final bytesToRead = remaining > chunkSize ? chunkSize : remaining;
        final chunk = await fRaf.read(bytesToRead);
        raf.writeFromSync(chunk);
        read += bytesToRead;

        // Progress update
        // double progress = read / fileSize; // 0.0 ~ 1.0
        // print('Progress: ${(progress * 100).toStringAsFixed(2)}%');
        onProgress?.call(read, fileSize, "[$name]: Writing....");
      }
      await fRaf.close();

      entries.add(
        BinaryFileEntry(name: name, size: fileSize, offset: dataOffset),
      );
    }

    // --- Write file list at the placeholder ---
    final currentPos = raf.positionSync();
    raf.setPositionSync(fileListOffset); // go back to placeholder

    final fileListBytes = utf8.encode(
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
    raf.writeFromSync(_intToBytes(fileListBytes.length));
    raf.writeFromSync(fileListBytes);

    raf.setPositionSync(currentPos); // go back to end

    onProgress?.call(loaded, total, "Completed....");
    await raf.close();
  }

  static Uint8List _intToBytes(int value) {
    final bytes = ByteData(4);
    bytes.setUint32(0, value, Endian.big);
    return bytes.buffer.asUint8List();
  }

  /// Open a binary file
  static Future<TBinary> readBinary(String path) async {
    final raf = await File(path).open();

    int readInt() {
      final bytes = raf.readSync(4);
      return ByteData.sublistView(bytes).getUint32(0, Endian.big);
    }

    // --- Header ---
    final headerLength = readInt();
    final headerBytes = raf.readSync(headerLength);
    final header = jsonDecode(utf8.decode(headerBytes));

    // --- Cover ---
    final hasCover = raf.readSync(1)[0];
    print(hasCover);
    Uint8List? cover;
    if (hasCover == 1) {
      final coverLength = readInt();
      cover = raf.readSync(coverLength);
    }

    // --- File list ---
    final fileListLength = readInt();
    final fileListBytes = raf.readSync(fileListLength);
    final fileListJson = jsonDecode(utf8.decode(fileListBytes)) as List;
    final fileList = fileListJson
        .map((e) => BinaryFileEntry.fromJson(e, filepath: path))
        .toList();

    await raf.close();

    return TBinary(
      header: TBinaryHeader.fromMap(header),
      cover: cover,
      fileList: fileList,
      filePath: path,
    );
  }

  Future<void> extractAll(
    Directory outDir, {
    void Function(int loaded, int total, String message)? onProgress,
  }) async {
    int loaded = 0;
    for (var file in fileList) {
      loaded++;
      onProgress?.call(loaded, fileList.length, '${file.name}: Extracting....');

      final outpath = '${outDir.path}${Platform.pathSeparator}${file.name}';
      file.extract(outpath, onProgress: onProgress);
    }
  }

  /// Read file data by entry index with streaming
  // Future<Uint8List> readFileData(int index) async {
  //   final entry = fileList[index];
  //   final raf = await File(filePath).open();
  //   raf.setPositionSync(entry.offset);

  //   final fileSize = entry.size;

  //   const chunkSize = 1024 * 1024; // 1MB
  //   final buffer = BytesBuilder();
  //   int read = 0;

  //   while (read < fileSize) {
  //     final remaining = fileSize - read;
  //     final toRead = remaining > chunkSize ? chunkSize : remaining;
  //     final chunk = raf.readSync(toRead);
  //     buffer.add(chunk);
  //     read += toRead;
  //   }

  //   await raf.close();
  //   return buffer.toBytes();
  // }
}
