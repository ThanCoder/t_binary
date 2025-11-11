// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:t_binary/src/core/binary_file_entry.dart';
import 'package:t_binary/src/core/func.dart';
import 'package:t_binary/src/core/t_binary_header.dart';
import 'package:t_binary/src/core/t_binary_result.dart';

typedef OnTBProgress = void Function(int loaded, int total, String message);

class TBinary {
  static const _footerMagic = 0x5442494E;
  static const _readFootOffset = 8; //read 8 byte

  ///
  /// Save large file using RandomAccessFile (streaming)
  ///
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
    onProgress?.call(0, 0, "Preparing....");

    header ??= TBinaryHeader.defaultConfig();

    final raf = await File(path).open(mode: FileMode.write);

    //[Header Length (4 bytes)][Header JSON][Cover Flag (1 byte)][Cover Data?][File Data...][File List][Footer]

    // --- Write header ---
    final headerBytes = utf8.encode(jsonEncode(header.toMap()));
    raf.writeFromSync(intToBytes(headerBytes.length));
    raf.writeFromSync(headerBytes);

    // --- Write cover ---
    if (cover != null) {
      raf.writeFromSync([1]); // cover exists
      raf.writeFromSync(intToBytes(cover.length));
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
      raf.writeFromSync(intToBytes64(fileSize));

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
          BinaryFileEntry(name: name, size: fileSize, offset: dataOffset)
            ..compressedSize = writtenBytes
            ..isCompressed = true
            ..date = DateTime.now(),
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
          await raf.writeFrom(chunk);
          read += bytesToRead;

          // Progress update
          onProgress?.call(read, total, "[$name]: Writing....");
        }
        await fRaf.close();

        entries.add(
          BinaryFileEntry(name: name, size: fileSize, offset: dataOffset)
            ..date = DateTime.now(),
        );
      }
    }

    // --- Write file list JSON ---
    final fileListOffset = await raf.position();
    final fileListBytes = utf8.encode(
      jsonEncode(entries.map((e) => e.toMap()).toList()),
    );
    await raf.writeFrom(intToBytes(fileListBytes.length));
    await raf.writeFrom(fileListBytes);

    // --- Write footer (fixed-length) ---
    // e.g. 'TBIN' 8 byes
    await raf.writeFrom(intToBytes(fileListOffset)); // 4 bytes offset
    await raf.writeFrom(intToBytes(_footerMagic)); // 4 bytes magic

    await raf.close();
    onProgress?.call(0, 0, "Completed....");
  }

  ///
  /// Open a binary file
  ///
  static Future<TBinaryResult> readBinary(String path) async {
    if (!await isBinaryFile(path)) {
      throw UnsupportedError('path: `$path` Unsupported Binary File!');
    }
    final file = File(path);
    final raf = await file.open();

    // --- Read header ---
    final headerLengthBytes = await raf.read(4);
    final headerLength = bytesToInt(headerLengthBytes);
    final headerBytes = await raf.read(headerLength);
    final headerJson = utf8.decode(headerBytes);
    final header = TBinaryHeader.fromMap(jsonDecode(headerJson));

    // --- Read cover ---
    final coverFlagBytes = await raf.read(1);
    final hasCover = coverFlagBytes[0] == 1;
    Uint8List? cover;

    if (hasCover) {
      final coverLengthBytes = await raf.read(4);
      final coverLength = bytesToInt(coverLengthBytes);
      cover = await raf.read(coverLength);
    }
    final fileDataStartOffset = await raf.position();

    // --- Find and read file list ---
    // Go to end to read footer first
    final fileSize = await file.length();

    // Read footer (last 12 bytes: 4 bytes offset + 4 bytes magic)
    await raf.setPosition(fileSize - _readFootOffset);

    final fileListOffsetBytes = await raf.read(4);
    final fileListOffset = bytesToInt(fileListOffsetBytes);

    // Read magic
    final magicBytes = await raf.read(4);
    final magic = bytesToInt(magicBytes);

    if (magic != _footerMagic) {
      throw Exception('Invalid file format: magic number mismatch');
    }

    await raf.setPosition(fileListOffset);
    final fileListLengthBytes2 = await raf.read(4);
    final fileListLength2 = bytesToInt(fileListLengthBytes2);
    final fileListBytes = await raf.read(fileListLength2);
    final fileListJson = utf8.decode(fileListBytes);

    final entries = (jsonDecode(fileListJson) as List)
        .map((e) => BinaryFileEntry.formMap(e, filepath: file.path))
        .toList();

    await raf.close();
    return TBinaryResult(
      header: header,
      cover: cover,
      entries: entries,
      filePath: file.path,
      fileListOffset: fileListOffset,
      fileDataStartOffset: fileDataStartOffset,
      magic: magic,
      fileSize: fileSize,
    );
  }

  static Future<bool> isBinaryFile(String path) async {
    final file = File(path);
    if (!file.existsSync()) return false;
    final fileSize = await file.length();
    final raf = await file.open();

    // Read footer (last 12 bytes: 4 bytes offset + 4 bytes magic)
    await raf.setPosition(fileSize - (_readFootOffset - 4));

    // Read magic
    final magicBytes = await raf.read(4);
    final magic = bytesToInt(magicBytes);

    if (magic != _footerMagic) {
      return false;
    }
    return true;
  }

  ///
  /// append file
  ///
  static Future<int> deleteEntry(
    String filePath,
    String entryName, {
    OnTBProgress? onProgress,
  }) async {
    final oldZip = File(filePath);
    final binary = await readBinary(filePath);
    final oldFileList = binary.entries;

    // check entry name already exists
    final index = oldFileList.indexWhere((e) => e.name == entryName);
    if (index == -1) {
      throw Exception('Entry Name: `$entryName` Not Found!');
    }

    // --- Remove target entry ---
    oldFileList.removeAt(index);

    final tmpFile = File('$filePath.tmp');
    final raf = await tmpFile.open(mode: FileMode.write);

    // --- Write header ---
    final headerBytes = utf8.encode(jsonEncode(binary.header.toMap()));
    raf.writeFromSync(intToBytes(headerBytes.length));
    raf.writeFromSync(headerBytes);

    // --- Write cover ---
    if (binary.cover != null) {
      raf.writeFromSync([1]); // cover exists
      raf.writeFromSync(intToBytes(binary.cover!.length));
      raf.writeFromSync(binary.cover!);
    } else {
      raf.writeFromSync([0]); // no cover
    }

    final oldRaf = await oldZip.open();
    // --- Write file data ---
    List<BinaryFileEntry> entries = [];
    for (var entry in oldFileList) {
      // compress
      final fileSize = entry.isCompressed ? entry.compressedSize : entry.size;

      // Move to old file offset
      await oldRaf.setPosition(entry.offset);

      // Write file size (8 bytes)
      await raf.writeFrom(intToBytes64(fileSize));

      // File data offset after writing size header
      final dataOffset = await raf.position();

      const chunkSize = 1024 * 1024; // 1MB chunks
      int read = 0;
      while (read < fileSize) {
        final remaining = fileSize - read;
        final bytesToRead = remaining > chunkSize ? chunkSize : remaining;
        final chunk = await oldRaf.read(bytesToRead);
        await raf.writeFrom(chunk);
        read += bytesToRead;

        // Progress update
        onProgress?.call(read, fileSize, "[${entry.name}]: Writing...");
      }

      entries.add(entry.copyWith(offset: dataOffset));
    }

    // --- Write file list JSON ---
    final fileListOffset = raf.positionSync();
    final fileListBytes = utf8.encode(
      jsonEncode(entries.map((e) => e.toMap()).toList()),
    );
    raf.writeFromSync(intToBytes(fileListBytes.length));
    raf.writeFromSync(fileListBytes);

    // --- Write footer (fixed-length) ---
    // e.g. 'TBIN' 8 byes
    raf.writeFromSync(intToBytes(fileListOffset)); // 4 bytes offset
    raf.writeFromSync(intToBytes(_footerMagic)); // 4 bytes magic

    await raf.close();
    await oldRaf.close();
    // rename
    await oldZip.delete();
    await tmpFile.rename(filePath);

    onProgress?.call(0, 0, "Completed....");
    // deleted index
    return index;
  }

  ///
  /// append file
  ///
  static Future<BinaryFileEntry> addEntry(
    String filePath,
    BFileEntry entry, {
    OnTBProgress? onProgress,
  }) async {
    if (!entry.file.existsSync()) {
      throw Exception('Entry File: `${entry.file.path}` Not Exists');
    }
    final binary = await readBinary(filePath);

    final entries = binary.entries;
    // check entry name already exists
    final index = entries.indexWhere((e) => e.name == entry.getName);
    if (index != -1) {
      throw Exception('Entry Name: `${entry.getName} Already Exists In TBin!`');
    }

    final zipFile = File(filePath);
    final raf = await zipFile.open(mode: FileMode.append);
    final fileSize = await zipFile.length();

    // --- Append new file data ---
    await raf.setPosition(await raf.length() - _readFootOffset);
    // Write file size first (8 bytes for large files)
    await raf.writeFrom(intToBytes64(entry.getSize));
    // current data offset
    final dataOffset = await raf.position();

    final name = entry.getName;
    final entryFile = entry.file;

    if (entry.isCompress) {
      // ---- Compress Writing ----
      int writtenBytes = 0;
      final inputStream = entryFile.openRead();
      final outputRaf = raf; // RandomAccessFile open for write

      await for (final chunk in inputStream.transform(ZLibEncoder())) {
        await outputRaf.writeFrom(chunk); // async write safely
        writtenBytes += chunk.length;
        Future.delayed(
          Duration.zero,
          () => onProgress?.call(
            writtenBytes,
            entry.getSize,
            "[$name]: Compressing...",
          ),
        );
      }

      entries.add(
        BinaryFileEntry(
          name: name,
          size: entry.getSize,
          offset: dataOffset,
          compressedSize: writtenBytes,
          isCompressed: true,
          date: DateTime.now(),
        ),
      );
    } else {
      // ---- Raw Writing ----
      final fRaf = await entryFile.open();
      const chunkSize = 1024 * 1024; // 1MB chunks
      int read = 0;
      while (read < fileSize) {
        final remaining = fileSize - read;
        final bytesToRead = remaining > chunkSize ? chunkSize : remaining;
        final chunk = await fRaf.read(bytesToRead);
        raf.writeFromSync(chunk);
        read += bytesToRead;

        // Progress update
        onProgress?.call(read, fileSize, "[$name]: Writing....");
      }
      await fRaf.close();

      entries.add(
        BinaryFileEntry(
          name: name,
          size: entry.getSize,
          offset: dataOffset,
          date: DateTime.now(),
        ),
      );
    }

    // --- Write file list JSON ---
    final fileListOffset = await raf.position();
    final fileListBytes = utf8.encode(
      jsonEncode(entries.map((e) => e.toMap()).toList()),
    );
    await raf.writeFrom(intToBytes(fileListBytes.length));
    await raf.writeFrom(fileListBytes);

    // --- Write footer (fixed-length) ---
    // e.g. 'TBIN' 8 byes
    await raf.writeFrom(intToBytes(fileListOffset)); // 4 bytes offset
    await raf.writeFrom(intToBytes(_footerMagic)); // 4 bytes magic

    await raf.close();
    onProgress?.call(0, 0, "Completed....");
    return entries.last;
  }
}
