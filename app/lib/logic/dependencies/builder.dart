import 'package:app_template/config.dart';
import 'package:app_template/core/network/auth_client.dart';
import 'package:app_template/core/network/network.dart';
import 'package:app_template/core/network/request_signer.dart';
import 'package:app_template/core/routing/app_router.dart';
import 'package:app_template/core/state/prefetchable.dart';
import 'package:app_template/core/storage/encryption.dart';
import 'package:app_template/core/storage/hive_storage.dart';
import 'package:app_template/core/storage/storage.dart';
import 'package:app_template/logic/services/global_exception_handler.dart';
import 'package:app_template/logic/services/notes_service.dart';
import 'package:app_template/logic/services/preferences_service.dart';
import 'package:app_template/router/default_router.dart';
import 'package:app_template/screens/note_create/note_create_controller.dart';
import 'package:app_template/screens/notes/notes_controller.dart';
import 'package:app_template/theme.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_simple_dependency_injection/injector.dart';

void buildDependencies(Injector injector) {
  // Platform / configuration.
  injector.map((injector) => const FlutterSecureStorage(), isSingleton: true);
  injector.map((injector) => AppConfig.fromEnv(), isSingleton: true);

  // Storage. Call `await injector.get<StorageFactory>().init()` in main()
  // before resolving any service that calls `StorageFactory.make`.
  injector.map<EncryptionManager>(
    (injector) => HiveEncryptionManager(),
    isSingleton: true,
  );
  injector.map<StorageFactory>(
    (injector) => HiveStorageFactory(encryptionManager: injector.get()),
    isSingleton: true,
  );

  // Services.
  injector.map<PrefetchManager>(
    (injector) => PrefetchManager(),
    isSingleton: true,
  );
  injector.map(
    (injector) => GlobalExceptionHandlerService(),
    isSingleton: true,
  );
  injector.map(
    (injector) => PreferencesService(factory: injector.get()),
    isSingleton: true,
  );
  injector.map(
    (injector) => NotesService(storageFactory: injector.get()),
    isSingleton: true,
  );

  // Theme.
  injector.map(
    (injector) => ThemeManager(preferencesService: injector.get()),
    isSingleton: true,
  );

  // Networking. Swap NoRequestSigner / NoAuthClient for real implementations
  // when the app talks to an authenticated backend.
  injector.map(
    (injector) => BaseURLHolder(injector.get<AppConfig>().baseUrl),
    isSingleton: true,
  );
  injector.map<RequestSigner>(
    (injector) => const NoRequestSigner(),
    isSingleton: true,
  );
  injector.map(
    (injector) => HttpRequestFactory(
      baseURLHolder: injector.get(),
      requestSigner: injector.get(),
    ),
    isSingleton: true,
  );
  injector.map((injector) => const HttpRequestPerformer(), isSingleton: true);
  injector.map<AuthClient>(
    (injector) => const NoAuthClient(),
    isSingleton: true,
  );

  // Routing.
  injector.map<AppRouter>(
    (injector) => DefaultGoRouterImplementation(),
    isSingleton: true,
  );

  // Screen controller factories (not singletons: one controller per screen).
  injector.map(
    (injector) => NotesControllerFactory(notesService: injector.get()),
  );
  injector.map(
    (injector) => NoteCreateControllerFactory(notesService: injector.get()),
  );
}
