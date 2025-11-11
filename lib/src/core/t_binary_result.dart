// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:io';
import 'dart:typed_data';

import 'package:t_binary/src/core/binary_file_entry.dart';
import 'package:t_binary/src/core/t_binary_header.dart';
import 'package:t_binary/t_binary.dart';

class TBinaryResult {
  final TBinaryHeader header;
  final Uint8List? cover;
  final List<BinaryFileEntry> entries;
  final String filePath;
  final int fileListOffset;
  final int fileDataStartOffset;
  final int magic;
  final int fileSize;
  TBinaryResult({
    required this.header,
    this.cover,
    required this.entries,
    required this.filePath,
    required this.fileListOffset,
    required this.fileDataStartOffset,
    required this.magic,
    required this.fileSize,
  });

  ///
  /// Add File or FileEntry
  ///
  Future<BinaryFileEntry> add(
    BFileEntry entry, {
    OnTBProgress? onProgress,
  }) async {
    final resEntry = await TBinary.addEntry(
      filePath,
      entry,
      onProgress: onProgress,
    );
    entries.add(resEntry);
    return resEntry;
  }

  ///
  /// extractAll
  ///
  Future<void> extractAll(Directory outDir, {OnTBProgress? onProgress}) async {
    if (!outDir.existsSync()) {
      await outDir.create();
    }
    for (var file in entries) {
      final outpath = '${outDir.path}${Platform.pathSeparator}${file.name}';
      // extract
      await file.extract(outpath, onProgress: onProgress);
    }
  }

  ///
  /// output cover data
  ///
  /// is exists -> save
  ///
  /// not exists -> nothing
  ///
  Future<void> saveCover(String outPath) async {
    if (cover == null) return;
    final file = File(outPath);
    await file.writeAsBytes(cover!);
  }
}
