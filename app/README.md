# Flutter App Template

A bootstrapper for new Flutter apps that follow the architecture rule stack in `../ARCHITECTURE.md`.

The template is a complete, runnable Flutter app (`app_template`) containing the shared core primitives, DI setup, theme, routing, localization, design-system widgets and one sample vertical slice (a paginated notes list backed by local storage).

## Bootstrap a new app

```bash
cd template
./bootstrap.sh my_app
# or choose a destination and organization id
ORG=com.acme ./bootstrap.sh my_app ../my_app
```

The script:

1. runs `flutter create` for a new Android/iOS app,
2. copies `lib/` and `test/` from this template,
3. replaces the template package name `app_template` with your app name,
4. runs `flutter pub get` and `flutter gen-l10n`.

Then:

```bash
cd ../my_app
flutter run
```

### Manual copy

If you prefer not to use the script, copy `pubspec.yaml`, `l10n.yaml`, `analysis_options.yaml`, `Makefile`, `lib/` and `test/` into a `flutter create`d project, replace all occurrences of `app_template` with your package name, run `flutter pub get`, then `flutter gen-l10n`.

## What is included

```
lib/
  main.dart                  composition root: DI, storage init, prefetch, error zone, runApp
  app.dart                   MaterialApp.router + ThemeManager provider
  config.dart                AppConfig.fromEnv() (--dart-define BASE_URL)
  theme.dart                 ThemeManager, palette tokens, ThemeData, ThemeExtension
  core/                      app-agnostic primitives (single barrel: core.dart)
    di/                      DependencyResolvable, DependencyHolder, context.get
    encoding/                MapCoder/MapEncodable + PaginatedList/PaginatedListCoder
    models/                  Identifiable, AppError/ObjectState/Snapshot
    network/                 APIException/APIError, HttpRequestFactory/Performer, BaseAPI, AuthenticatedAPI, AuthClient, RequestSigner
    pagination/              PaginationDataSource, BasePaginatedController, BaseCreatedSortedPaginatedList, PaginatedListController
    routing/                 AppRouter abstraction
    state/                   SafeChangeNotifier, IDisposable, Prefetch/PrefetchManager
    storage/                 Storage/StorageFactory abstractions + encrypted Hive implementation
  logic/
    dependencies/builder.dart  ALL dependency registrations
    performing_mixin.dart      in-flight command tracking + error reporting
    services/                  preferences + sample notes service and model
  l10n/                      app_en.arb + context.l10n + ILocalized/Localized
  router/                    Routes, PageBuilder/RouteComponent/DefaultPage, go_router adapter
  screens/                   sample features: notes (paginated list) + note_create (modal)
  widgets/                   design-system pieces and BuildContext helpers
```

The sample `notes` feature is intentionally small and fully local (no backend required). It demonstrates the full vertical slice: model + coder, storage-backed service, paginated controller, sliver UI, controller factory, modal route, DI registration, prefetch and l10n. Replace or delete it when building your real first feature.

## Configure and extend

- **Backend URL:** `AppConfig.fromEnv()` reads `BASE_URL` from `--dart-define=BASE_URL=...`; default is `https://api.example.com/`.
- **Theme:** edit color tokens and `AppCardTheme` in `lib/theme.dart`.
- **API:** add an `XxxApi` interface + implementation extending `AuthenticatedAPI` or `BaseAPI`, register it in `builder.dart`, and decode responses with model coders.
- **Auth:** implement `AuthClient.refreshSession()` and a sign-in service; wire the sign-in UI as the root route's auth gate.
- **Locales:** add `lib/l10n/app_<locale>.arb` with the same keys and add the locale to the generated `supportedLocales` via `l10n.yaml`/Flutter's locale list.
- **Assets/fonts:** add directories to `pubspec.yaml`, add `flutter_gen` + `build_runner` when needed, and use generated asset accessors.
- **Tests:** see `test/note_coder_test.dart`; add controller/service tests as features grow.

## Rules cheat sheet

- Screens bind controllers with `ChangeNotifierProvider` + `context.withErrorHandling(...)`; read state with `context.select(...)`, call methods with `context.read(...)` inside `Builder`s.
- Controllers extend `SafeChangeNotifier`, never touch `BuildContext`, and are created by factories implementing `DependencyResolvable`.
- All wiring is in `lib/logic/dependencies/builder.dart`; nothing is constructed statically.
- Persistence goes through `StorageFactory.make(StorageConfiguration(name:, version:))`; bump `version` when the stored shape changes.
- All user-facing text goes through `context.l10n` (or `ILocalized`/`Localized` in controllers).
- All colors/styles come from theme tokens and `ThemeExtension`s.
- Dispose every subscription, listener and controller in `dispose()`.

Full rules, rationale and recipes: `../ARCHITECTURE.md`.
