import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/core/state/base_controller.dart';
import 'package:app_template/logic/performing_mixin.dart';
import 'package:app_template/logic/services/notes_service.dart';
import 'package:app_template/widgets/build_context_extensions.dart';

class NoteCreateControllerFactory implements DependencyResolvable {
  final NotesService _notesService;

  const NoteCreateControllerFactory({required NotesService notesService})
    : _notesService = notesService;

  NoteCreateController make() => NoteCreateController(_notesService);
}

class NoteCreateController extends SafeChangeNotifier
    with UIErrorMixin, PerformingMixin<Exception> {
  final NotesService _notesService;

  NoteCreateController(this._notesService);

  Future<bool> save(String title) async {
    final result = await perform(() => _notesService.addNote(title));
    return result.success;
  }
}
