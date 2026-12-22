import 'package:app_template/core/encoding/map_coding.dart';
import 'package:app_template/core/encoding/paginated_list.dart';
import 'package:app_template/logic/services/models/note.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Note.coder', () {
    test('round-trips a note', () {
      const note = Note(id: '1', title: 'Hello', created: 42);
      final map = note.toMap();
      expect(map, {'id': '1', 'title': 'Hello', 'created': 42});
      expect(Note.coder.decode(map), note);
    });

    test('decodes a list of notes', () {
      final decoded = Note.coder.decodeList([
        {'id': '1', 'title': 'A', 'created': 1},
        {'id': '2', 'title': 'B', 'created': 2},
      ]);
      expect(decoded, [
        const Note(id: '1', title: 'A', created: 1),
        const Note(id: '2', title: 'B', created: 2),
      ]);
    });

    test('returns null for null input', () {
      expect(Note.coder.decode(null), isNull);
      expect(Note.coder.decodeList(null), isNull);
    });
  });

  group('PaginatedListCoder', () {
    test('round-trips a paginated list', () {
      const coder = PaginatedListCoder<Note>(Note.coder);
      const list = PaginatedList(
        items: [Note(id: '1', title: 'A', created: 1)],
        hasMore: true,
        total: 5,
      );
      final map = coder.toMap(list);
      expect(map[PaginatedListCoder.kHasMore], isTrue);
      final decoded = coder.fromMap(map);
      expect(decoded.items, list.items);
      expect(decoded.hasMore, isTrue);
      expect(decoded.total, 5);
    });
  });
}
