import 'package:app_template/core/state/base_controller.dart';
import 'package:app_template/core/state/prefetchable.dart';
import 'package:app_template/core/storage/storage.dart';
import 'package:app_template/logic/services/models/note.dart';

/// Local-first note store backed by an encrypted Hive box.
///
/// This is the template's end-to-end example of a prefetched service:
/// storage -> model coder -> service -> paginated controller -> screen.
class NotesService extends SafeChangeNotifier implements Prefetch {
  static const _storageName = 'notes';
  static const _storageVersion = '1';

  final Storage<String, Map<String, dynamic>> _storage;

  List<Note> _notes = [];

  NotesService({required StorageFactory storageFactory})
    : _storage = storageFactory.make(
        StorageConfiguration(name: _storageName, version: _storageVersion),
      );

  List<Note> get notes => List.unmodifiable(_notes);

  Note? noteById(String id) {
    for (final note in _notes) {
      if (note.id == id) {
        return note;
      }
    }
    return null;
  }

  @override
  Future<void> prefetch() async {
    final stored = await _storage.find();
    _notes = stored.values.map(Note.coder.fromMap).toList();
    notifyListeners();
  }

  Future<Note> addNote(String title) async {
    final now = DateTime.now();
    final note = Note(
      id: now.microsecondsSinceEpoch.toString(),
      title: title,
      created: now.millisecondsSinceEpoch,
    );
    await _storage.put(note.id, note.toMap());
    _notes.add(note);
    notifyListeners();
    return note;
  }

  Future<void> deleteNote(String id) async {
    await _storage.deleteAll([id]);
    _notes.removeWhere((note) => note.id == id);
    notifyListeners();
  }

  Future<void> clear() async {
    await _storage.clear();
    _notes = [];
    notifyListeners();
  }

  Future<void> close() => _storage.close();
}
