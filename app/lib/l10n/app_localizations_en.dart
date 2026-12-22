// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'App Template';

  @override
  String get notesTitle => 'Notes';

  @override
  String get addNote => 'Add note';

  @override
  String get noteTitleLabel => 'Title';

  @override
  String get noteTitleHint => 'What is on your mind?';

  @override
  String get noteTitleRequired => 'Please enter a title';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get ok => 'Ok';

  @override
  String get goBack => 'Go back';

  @override
  String get retry => 'Retry';

  @override
  String get loadMore => 'Load more';

  @override
  String get emptyNotes => 'No notes yet. Add your first one!';

  @override
  String get errorHappened => 'Something went wrong';

  @override
  String get unknownError => 'Something went wrong. Please try again.';

  @override
  String get permissionDenied => 'Permission denied';

  @override
  String get notFound => 'Not found';

  @override
  String areYouSureWantTo(String action) {
    return 'Are you sure you want to $action?';
  }
}
