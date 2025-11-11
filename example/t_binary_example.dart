import 'dart:io';
import 'package:t_binary/t_binary.dart';

void main() async {
  try {
    await compress();
    await deCompress();

    print('done');
  } catch (e) {
    print(e.toString());
  }
}

Future<void> deCompress() async {
  final dist = Directory('dist');
  if (!dist.existsSync()) {
    await dist.create();
  }

  final res = await TBinary.readBinary('compress.tzip');
  print(res.header.toMap());
  print('cover: ${res.cover}');

  for (var file in res.fileList) {
    print(
      'name: ${file.name} - isCompressed: ${file.isCompressed} - size: ${file.size} - compressedSize: ${file.compressedSize} offset: ${file.offset}',
    );
  }
  // final one = res.fileList.first;
  // await one.extract(
  //   '${dist.path}/${one.name}',
  //   onProgress: (loaded, total, message) {
  //     print(
  //       'Progress: ${((loaded / total) * 100).toStringAsFixed(2)}% - message: $message',
  //     );
  //   },
  // );

  await res.extractAll(
    dist,
    onProgress: (loaded, total, message) {
      print(
        'Progress: ${((loaded / total) * 100).toStringAsFixed(2)}% - message: $message',
      );
    },
  );
}

Future<void> compress() async {
  List<String> filePaths = [
    '/home/than/Documents/manga.site.txt',
    '/home/than/projects/plugins/t_db/apyar/apyar.db',
    '/home/than/projects/plugins/t_db/apyar/apyar.db.lock',
    '/home/than/Videos/the_most_important_Next.js.mp4',
    '/home/than/Documents/test2.pdf',
    '/home/than/Documents/Eric_Freeman_-_Head_First_Design_Patterns_-_2004.pdf',
  ];
  await TBinary.writeBinary(
    'compress.tzip',
    // 'apyar.tzip',
    isCompress: true,
    filePaths: filePaths,
    onProgress: (loaded, total, message) {
      print(
        'Progress: ${((loaded / total) * 100).toStringAsFixed(2)}% - message: $message',
      );
    },
  );
}
