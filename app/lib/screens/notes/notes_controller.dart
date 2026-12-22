import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/core/encoding/paginated_list.dart';
import 'package:app_template/core/pagination/base_paginated_controller.dart';
import 'package:app_template/core/pagination/sorted_paginated_controller.dart';
import 'package:app_template/logic/services/models/note.dart';
import 'package:app_template/logic/services/notes_service.dart';

class NotesControllerFactory implements DependencyResolvable {
  final NotesService _notesService;

  const NotesControllerFactory({required NotesService notesService})
    : _notesService = notesService;

  NotesController make() {
    final controller = NotesController._(
      _notesService,
      _NotesDataSource(_notesService),
    );
    controller.init();
    return controller;
  }
}

class _NotesDataSource implements PaginationDataSource<Note> {
  final NotesService _notesService;

  const _NotesDataSource(this._notesService);

  @override
  Future<PaginatedList<Note>> fetchNext(
    String? lastId,
    int limit,
    dynamic args,
  ) async {
    final sorted = [..._notesService.notes]
      ..sort((a, b) => -a.created.compareTo(b.created));
    var start = 0;
    if (lastId != null) {
      final index = sorted.indexWhere((note) => note.id == lastId);
      start = index == -1 ? 0 : index + 1;
    }
    final end = (start + limit).clamp(0, sorted.length);
    final items = sorted.sublist(start, end);
    return PaginatedList(
      items: items,
      hasMore: end < sorted.length,
      total: sorted.length,
    );
  }
}

class NotesController extends BaseCreatedSortedPaginatedList<Note> {
  final NotesService _notesService;

  NotesController._(this._notesService, PaginationDataSource<Note> dataSource)
    : super(dataSource, 10);

  void init() {
    _notesService.addListener(_onNotesChanged);
    loadNext();
  }

  void _onNotesChanged() {
    reload();
  }

  Future<void> refresh() => reload();

  Future<void> deleteNote(String id) => _notesService.deleteNote(id);

  @override
  void dispose() {
    _notesService.removeListener(_onNotesChanged);
    super.dispose();
  }
}
