import 'dart:async';

import 'package:app_template/app.dart';
import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/core/routing/app_router.dart';
import 'package:app_template/core/state/prefetchable.dart';
import 'package:app_template/core/storage/storage.dart';
import 'package:app_template/logic/dependencies/builder.dart';
import 'package:app_template/logic/services/global_exception_handler.dart';
import 'package:app_template/logic/services/notes_service.dart';
import 'package:app_template/logic/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_simple_dependency_injection/injector.dart';

void main() {
  final injector = Injector();
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      buildDependencies(injector);
      // Storage factory must be initialized before any service calls `make`.
      await injector.get<StorageFactory>().init();
      final preferences = injector.get<PreferencesService>();
      final notes = injector.get<NotesService>();
      final prefetch = injector.get<PrefetchManager>();
      prefetch.register(preferences);
      prefetch.register(notes);
      await prefetch.prefetch();
      // Resolve the router early so GoRouter state is ready for the first frame.
      injector.get<AppRouter>();
      runApp(DependencyHolder(injector: injector, child: const App()));
    },
    (exception, stackTrace) {
      injector.get<GlobalExceptionHandlerService>().handleException(
        exception,
        stackTrace,
      );
    },
  );
}
