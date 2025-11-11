// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:t_binary/src/core/binary_file_entry.dart';
import 'package:t_binary/src/core/t_binary_header.dart';

typedef OnTBProgress = void Function(int loaded, int total, String message);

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
    bool isCompress = false,
    OnTBProgress? onProgress,
  }) async {
    int total = 0;
    int loaded = 0;
    onProgress?.call(0, loaded, "Preparing....");

    header ??= TBinaryHeader.defaultConfig();

    final raf = await File(path).open(mode: FileMode.write);

    //[Header Length (4 bytes)][Header JSON][Cover Flag (1 byte)][Cover Data?][File Data...][File List][Footer]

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

    // --- Write file data ---
    List<BinaryFileEntry> entries = [];
    for (var filePath in filePaths) {
      // progres
      final name = filePath.split(Platform.pathSeparator).last;
      if (isCompress) {
        onProgress?.call(loaded, total, "[$name]: Compressing...");
      } else {
        onProgress?.call(loaded, total, "[$name]: Adding....");
      }

      final file = File(filePath);
      final fileSize = await file.length();
      total = fileSize;
      // Write file size first (8 bytes for large files)
      raf.writeFromSync(_intToBytes64(fileSize));

      // now get offset = start of actual file data
      final dataOffset = raf.positionSync();

      if (isCompress) {
        // ---- Compress Writing ----
        int writtenBytes = 0;
        final inputStream = file.openRead();
        final outputRaf = raf; // RandomAccessFile open for write

        await for (final chunk in inputStream.transform(ZLibEncoder())) {
          await outputRaf.writeFrom(chunk); // async write safely
          writtenBytes += chunk.length;
          onProgress?.call(writtenBytes, fileSize, "[$name]: Compressing...");
        }

        entries.add(
          BinaryFileEntry(
            name: name,
            size: fileSize,
            offset: dataOffset,
            compressedSize: writtenBytes,
            isCompressed: true,
          ),
        );
      } else {
        // ---- Raw Writing ----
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
          onProgress?.call(read, total, "[$name]: Writing....");
        }
        await fRaf.close();

        entries.add(
          BinaryFileEntry(name: name, size: fileSize, offset: dataOffset),
        );
      }
    }

    // --- Write file list JSON ---
    final fileListOffset = raf.positionSync();
    final fileListBytes = utf8.encode(
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
    raf.writeFromSync(_intToBytes(fileListBytes.length));
    raf.writeFromSync(fileListBytes);

    // --- Write footer (fixed-length) ---
    // e.g. 'TBIN'
    const footerMagic = 0x5442494E;
    raf.writeFromSync(_intToBytes(fileListOffset)); // 4 or 8 bytes offset
    raf.writeFromSync(_intToBytes(fileListBytes.length)); // 4 bytes length
    raf.writeFromSync(_intToBytes(footerMagic)); // 4 bytes magic

    await raf.close();
    onProgress?.call(0, 0, "Completed....");
  }

  /// Open a binary file
  static Future<TBinary> readBinary(String path) async {
    final file = File(path);
    final raf = await file.open();

    // --- Read header ---
    final headerLengthBytes = await raf.read(4);
    final headerLength = _bytesToInt(headerLengthBytes);
    final headerBytes = await raf.read(headerLength);
    final headerJson = utf8.decode(headerBytes);
    final header = TBinaryHeader.fromMap(jsonDecode(headerJson));

    // --- Read cover ---
    final coverFlagBytes = await raf.read(1);
    final hasCover = coverFlagBytes[0] == 1;
    Uint8List? cover;

    if (hasCover) {
      final coverLengthBytes = await raf.read(4);
      final coverLength = _bytesToInt(coverLengthBytes);
      cover = await raf.read(coverLength);
    }

    // --- Find and read file list ---
    // Go to end to read footer first
    final fileSize = await file.length();

    // Read footer (last 12 bytes: 4 bytes offset + 4 bytes length + 4 bytes magic)
    await raf.setPosition(fileSize - 12);

    final fileListOffsetBytes = await raf.read(4);
    final fileListOffset = _bytesToInt(fileListOffsetBytes);

    await raf.read(4);
    // final fileListLengthBytes = await raf.read(4);
    // final fileListLength = _bytesToInt(fileListLengthBytes);

    final magicBytes = await raf.read(4);
    final magic = _bytesToInt(magicBytes);

    const expectedMagic = 0x5442494E; // 'TBIN'
    if (magic != expectedMagic) {
      throw Exception('Invalid file format: magic number mismatch');
    }

    // Read file list
    await raf.setPosition(fileListOffset);
    final fileListLengthBytes2 = await raf.read(4);
    final fileListLength2 = _bytesToInt(fileListLengthBytes2);
    final fileListBytes = await raf.read(fileListLength2);
    final fileListJson = utf8.decode(fileListBytes);

    final fileList = (jsonDecode(fileListJson) as List)
        .map((e) => BinaryFileEntry.fromJson(e, filepath: file.path))
        .toList();

    await raf.close();

    return TBinary(
      header: header,
      cover: cover,
      fileList: fileList,
      filePath: file.path,
    );
  }

  Future<void> extractAll(Directory outDir, {OnTBProgress? onProgress}) async {
    for (var file in fileList) {
      final outpath = '${outDir.path}${Platform.pathSeparator}${file.name}';
      // extract
      await file.extract(outpath, onProgress: onProgress);
    }

    // decompress
    // for (var inputPath in compressedPath) {
    //   final output = inputPath.replaceAll('-compressed', '');
    //   await decompressLargeFile(inputPath, output, onProgress: onProgress);
    // }
  }

  static Uint8List _intToBytes(int value) {
    final bytes = ByteData(4);
    bytes.setUint32(0, value, Endian.big);
    return bytes.buffer.asUint8List();
  }

  static Uint8List _intToBytes64(int value) {
    final bytes = Uint8List(8);
    final bd = ByteData.sublistView(bytes);
    bd.setUint64(0, value, Endian.big);
    return bytes;
  }

  static int _bytesToInt(Uint8List bytes) {
    final bd = ByteData.sublistView(bytes);
    return bd.getUint32(0, Endian.big);
  }

  // static int _bytesToInt64(Uint8List bytes) {
  //   final bd = ByteData.sublistView(bytes);
  //   return bd.getUint64(0, Endian.big);
  // }
}
