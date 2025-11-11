import 'package:t_binary/src/core/internal.dart';

class TBinaryHeader {
  final String title;
  final String owner;
  final String type;
  final String description;
  final DateTime date;
  final int version;
  const TBinaryHeader({
    required this.title,
    required this.owner,
    required this.type,
    required this.description,
    required this.date,
    required this.version,
  });

  factory TBinaryHeader.defaultConfig({
    String title = 'Untitled',
    String? description,
    String? type,
  }) {
    return TBinaryHeader(
      title: title,
      owner: 'ThanCoder',
      type: type ?? 'general',
      description: description ?? '',
      date: DateTime.now(),
      version: 2,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'title': title,
      'owner': owner,
      'type': type,
      'description': description,
      'date': date.millisecondsSinceEpoch,
      'version': version,
    };
  }

  factory TBinaryHeader.fromMap(Map<String, dynamic> map) {
    return TBinaryHeader(
      title: map.getString(['title']),
      owner: map.getString(['owner']),
      type: map.getString(['type']),
      description: map.getString(['description']),
      date: DateTime.fromMillisecondsSinceEpoch(map.getInt(['date'])),
      version: map.getInt(['version'], def: 1),
    );
  }
}
