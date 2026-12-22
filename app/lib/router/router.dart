import 'package:app_template/router/page_builder.dart';
import 'package:app_template/screens/note_create/note_create_screen.dart';
import 'package:app_template/screens/notes/notes_screen.dart';
import 'package:app_template/widgets/adaptive_modal_page.dart';
import 'package:flutter/material.dart';

class Routes {
  Routes._();

  static const rMain = '/';
  static const rNoteCreate = 'note-create';

  static const mainPageName = 'root';

  static const kId = 'id';

  static const notesPageBuilder = NotesPageBuilder();
  static const noteCreatePageBuilder = NoteCreatePageBuilder();
}

class NotesPageBuilder implements PageBuilder<dynamic> {
  const NotesPageBuilder();

  @override
  Page<dynamic> buildPage(RouteComponent component, LocalKey? key) {
    return DefaultPage<dynamic>(
      key: key,
      name: Routes.mainPageName,
      arguments: component.args,
      builder: (context) => const NotesScreen(),
    );
  }
}

class NoteCreatePageBuilder implements PageBuilder<dynamic> {
  const NoteCreatePageBuilder();

  @override
  Page<dynamic> buildPage(RouteComponent component, LocalKey? key) {
    return AdaptiveModalPage<dynamic>(
      key: key,
      name: component.name,
      arguments: component.args,
      maxHeightCoefficient: 0.7,
      builder: (context) => const NoteCreateScreen(),
    );
  }
}
