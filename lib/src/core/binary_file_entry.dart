import 'dart:io';

class BinaryFileEntry {
  String name;
  int size;
  int offset;
  String? filePath;

  BinaryFileEntry({
    required this.name,
    required this.size,
    required this.offset,
    this.filePath,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'size': size,
    'offset': offset,
  };

  factory BinaryFileEntry.fromJson(
    Map<String, dynamic> json, {
    String? filepath,
  }) => BinaryFileEntry(
    name: json['name'],
    size: json['size'],
    offset: json['offset'],
    filePath: filepath,
  );
  @override
  String toString() {
    return 'name: $name\n';
  }

  /// Read file data by entry index with streaming
  Future<void> extract(
    String outpath, {
    void Function(int loaded, int total, String message)? onProgress,
  }) async {
    if (filePath == null) {
      throw Exception('[filePath]: `$filePath` is Null!');
    }
    final raf = await File(filePath!).open();
    raf.setPositionSync(offset);

    final fileSize = size;
    const chunkSize = 1024 * 1024; // 1MB
    int read = 0;

    // Open output file for writing
    final outFile = File(outpath);
    final outRaf = await outFile.open(mode: FileMode.write);
    final outName = outpath.split(Platform.pathSeparator).last;

    while (read < fileSize) {
      final remaining = fileSize - read;
      final toRead = remaining > chunkSize ? chunkSize : remaining;

      final chunk = raf.readSync(toRead);
      await outRaf.writeFrom(chunk); // write to output file

      read += toRead;

      // Optional: print progress
      onProgress?.call(read, fileSize, "$outName :Extracting...");
      // double progress = read / fileSize;
      // print('Progress: ${(progress * 100).toStringAsFixed(2)}%');
    }

    await raf.close();
    await outRaf.close();
  }
}
