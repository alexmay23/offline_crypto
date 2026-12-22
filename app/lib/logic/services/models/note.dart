import 'package:app_template/core/encoding/map_coding.dart';
import 'package:app_template/core/pagination/sorted_paginated_controller.dart';

class Note implements MapEncodable, CreatedIdentifiable {
  @override
  final String id;

  final String title;

  @override
  final int created;

  const Note({required this.id, required this.title, required this.created});

  @override
  String get essenceId => id;

  static const MapCoder<Note> coder = _NoteCoder();

  @override
  Map<String, dynamic> toMap() => coder.toMap(this);

  Note copyWith({String? id, String? title, int? created}) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      created: created ?? this.created,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Note &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          created == other.created;

  @override
  int get hashCode => id.hashCode ^ title.hashCode ^ created.hashCode;

  @override
  String toString() => 'Note{id: $id, title: $title, created: $created}';
}

class _NoteCoder implements MapCoder<Note> {
  static const kId = 'id';
  static const kTitle = 'title';
  static const kCreated = 'created';

  const _NoteCoder();

  @override
  Note fromMap(Map<String, dynamic> map) {
    return Note(
      id: map[kId] as String,
      title: map[kTitle] as String? ?? '',
      created: map[kCreated] as int? ?? 0,
    );
  }

  @override
  Map<String, dynamic> toMap(Note value) {
    return {kId: value.id, kTitle: value.title, kCreated: value.created};
  }
}
