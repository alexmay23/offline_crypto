# Flutter App Architecture & Code Rule Stack

A reusable architecture and coding rule stack for Flutter applications, derived from the RKZ app. Use this document as the blueprint when generating a new Flutter app or adding features to an existing one.

- **Reference implementation:** the RKZ app (see the mapping in §18). RKZ is an example of the rules, not a product template — do not carry its domain features, branding, secrets or endpoints into a new app.
- **Normative language:** **MUST** = required for any project following this stack; **SHOULD** = default unless the project has a reason to deviate; **MAY** = optional module.
- **Placeholders:** `<app>` = Dart package name (snake_case, e.g. `rkz`), `<Feature>` = feature name (PascalCase for classes, snake_case for files), `<domain>` = service/domain name.

---

## 0. How to use this document

1. **New app:** follow §1–§14, scaffold in the order of §15.1, and implement one vertical slice (screen → controller → service → model → API/storage) before building more.
2. **Add a feature/screen:** use the recipe in §15.2 and the templates in §5, §6, §12.
3. **Data work:** use §7–§10 (services, storage, networking, models, pagination, realtime).
4. **Review:** use §16 (style/quality gates) and §17 (Do/Don't).
5. **Check what to copy from RKZ:** §18 maps every rule to its concrete RKZ class/file and lists what is RKZ-specific.

---

## 1. Stack and principles

| Concern | Standard in this stack | Notes |
|---|---|---|
| Framework | Flutter (Material 3), Dart 3 | mobile-first (Android/iOS); web supported where cheap |
| State | `provider` + `ChangeNotifier` wrapped in `SafeChangeNotifier`; `rxdart` for streams | no Riverpod/Bloc/GetX/MobX |
| Dependency injection | constructor injection into controller factories, registered in one composition-root file; lightweight service locator (`Injector`) exposed via an `InheritedWidget` (`DependencyHolder`) + `context.get<T>()` | no static singletons |
| Routing | `go_router` behind an `AppRouter` abstraction; declarative `PageBuilder` wrappers per screen | one route constants class; no raw router calls from widgets |
| Persistence | key-value `Storage` abstraction (Hive implementation, encrypted on native) + secure storage for secrets | no direct Hive/SharedPreferences access in UI or controllers |
| Serialization | hand-written `MapCoder`s (`toMap`/`fromMap`), explicit snake_case JSON keys | deliberate: generic coders/interfaces, stable explicit keys, no build step; boilerplate is cheap with AI (§9.1) |
| Networking | `http` wrapped in a request factory + performer; typed API interface; authenticated base handles signing and 401 refresh | no raw `http` calls outside the network layer |
| Localization | Flutter `gen-l10n` + ARB files + `context.l10n` extension | all user-visible text localized |
| Assets/fonts | `flutter_gen` generated accessors | never hardcode asset paths |
| Errors | transport errors → `APIException`/`APIError`; UI initial-load error state → `AppError`; transient errors → bottom-sheet `showError`; global handler for uncaught errors | never show raw exceptions to users |
| Platform capabilities | abstract interface + implementation(s) wired through DI | no `Platform.isX` checks in UI |
| Lints/format | `flutter_lints`, `dart format` (80 cols) | no custom lint file required |

### Non-negotiable rules
1. **MUST** keep screens free of business logic, networking and storage access; screens talk only to controllers.
2. **MUST** keep controllers UI-free: no `BuildContext`, widgets, navigation or theme access.
3. **MUST** construct all services, APIs, storage and controller factories in the single DI composition root.
4. **MUST** serialize/deserialize API and storage data through explicit `MapCoder`s.
5. **MUST** route every user-visible string through localization.
6. **MUST** source all colors, text styles and component styling from theme tokens/`ThemeExtension`s.
7. **MUST** expose loading, error and empty states for every async view.
8. **MUST** release subscriptions, listeners, controllers and observers in `dispose()` and guard notifications after dispose.
9. **MUST NOT** add new state-management, serialization or codegen libraries to the stack without a project-level decision.

---

## 2. Canonical project layout

Use this layout for a new app (it mirrors the reference implementation; if you rename a folder, rename consistently across the project):

```
lib/
  main.dart                     # composition root: DI, prefetch, error zone, runApp
  app.dart                      # root MaterialApp.router + app-level providers (theme)
  config.dart                   # small runtime globals if unavoidable (deep-link initial URL, etc.)
  theme.dart                    # theme manager, color tokens, TextTheme, ThemeExtensions
  l10n/                         # ARB files, generated localizations, l10n context extension
  gen/                          # GENERATED: assets/fonts accessors (do not edit)
  core/                         # app-agnostic primitives (or a shared package — see below)
  logic/
    dependencies/builder.dart   # ALL dependency registrations
    services/
      api.dart                  # API interfaces + implementation
      models/                   # plain data models + coders
      <domain>_service.dart     # app-level services (single domain each)
      <preferences/object_state/...>  # cross-cutting stores
    pagination/                 # base paginated controllers
    performing_mixin.dart       # in-flight command tracking
    <capability>/               # platform capability: interface + *_io.dart (+ *_web.dart)
    extensions.dart             # small pure helpers
  router/
    router.dart                 # route constants + PageBuilder implementations
    go_router.dart              # AppRouter adapter + goRoute extension
    default_router.dart         # GoRouter route tree
  screens/
    <feature>/
      <feature>_screen.dart
      <feature>_controller.dart # XControllerFactory + XController together
    main/                       # app shell / tabs / auth gate if the app has them
  widgets/                      # design system + shared widgets + BuildContext helpers
```

Outside `lib/` (or inside `lib/core/`): `assets/`, `scripts/` (env export + build/release scripts), `Makefile`, `android/`, `ios/`.

### Shared core: package vs. local folder
- Put app-agnostic primitives (state base class, DI holder, prefetch manager, storage/network/error/encoding abstractions, pagination bases) in a **shared core package** (e.g. `packages/core` or a sibling package) when more than one app will use them; otherwise keep them under `lib/core/`.
- Export shared core through **one barrel file** (e.g. `package:<core>/core.dart`) and import that barrel everywhere.
- **MUST NOT** let core depend on product features, screens, routes, strings or brand colors.
- **MUST NOT** copy core primitives into the app package; import them from the core barrel.
- App code imports itself with `package:<app>/...` (no relative imports across folders).

---

## 3. Layers and dependency direction

```
widgets / screens        (StatelessWidget; context.select/read; l10n; theme)
        │  read getters / call methods
        ▼
controllers              (SafeChangeNotifier; no BuildContext; no widgets)
        │  constructor-injected
        ▼
services                 (singleton domain services; may extend SafeChangeNotifier)
        │
        ├──► API layer          (abstract XxxAPI + implementation extending authenticated base)
        ├──► Storage layer      (StorageFactory + boxes; secure storage; preferences)
        └──► Stream sources     (storage streams, websocket topic subscriber, push handlers)
```

| Layer | May depend on | MUST NOT depend on |
|---|---|---|
| Models | encoding library only | Flutter UI, services, screens |
| API layer | network core, request signer | storage, services, UI |
| Services | API layer, storage, other services, stream sources, models | widgets, screens, `BuildContext` |
| Controllers | services, models, view models, error/perform mixins, localization abstractions | widgets, `BuildContext`, navigator, theme, API/storage directly |
| Screens/widgets | controllers, design-system widgets, theme, l10n, router abstraction | services, API, storage, platform plugins directly |
| Router | screen constructors, route constants | business logic, services |
| Core | third-party infrastructure only | app/domain code |

Additional rules:
- Platform side effects (permissions, haptics, launchers, share, review, update prompts) live behind capability interfaces (§14), never raw in screens.
- If a screen needs data from a service, route it through its controller. If two screens share behavior, share the service, not the controller.

---

## 4. Core primitives contract

Implement/provide these once in core; every app and feature builds on them.

### 4.1 State base
```dart
abstract interface class IDisposable { void dispose(); }

abstract class SafeChangeNotifier extends ChangeNotifier implements IDisposable {
  bool disposed = false;
  @override
  void dispose() { disposed = true; super.dispose(); }
  @override
  void notifyListeners() { if (!disposed) super.notifyListeners(); }
}
```
- All controllers and observable services **MUST** extend `SafeChangeNotifier`, never bare `ChangeNotifier`.

### 4.2 Prefetch
```dart
abstract class Prefetch { Future<void> prefetch(); }

class PrefetchManager implements Prefetch {
  final List<Prefetch> _children = [];
  void register(Prefetch prefetch) => _children.add(prefetch);
  @override
  Future<void> prefetch() async {
    await Future.wait(_children.map((e) => e.prefetch()));
  }
}
```
- Services that need async setup before synchronous getters/collections work **MUST** implement `Prefetch`.

### 4.3 DI resolution from `BuildContext`
- `DependencyResolvable` is a marker interface implemented by anything resolvable from a widget's context (controller factories, router, theme manager, capability interfaces, cross-screen stateful services exposed as resolvable).
- `DependencyHolder` is an `InheritedWidget` holding the DI container; `context.get<T extends DependencyResolvable>()` reads it:
```dart
abstract class DependencyResolvable {}

extension DependencyHolderExtension on BuildContext {
  T get<T extends DependencyResolvable>({String? key}) =>
      DependencyHolder.getFrom(this).injector.get<T>(key: key);
}
```
- Instance creation uses the DI library's injector (`injector.map`, `injector.get`).

### 4.4 AppRouter abstraction
```dart
abstract class AppRouter extends DependencyResolvable {
  RouterConfig<Object> get config;
  bool get isSingleScreen;
  Future<T?> pushNamed<T>(
    String name, {
    Map<String, String>? pathParameters,
    Map<String, String>? queryParameters,
  });
  void replace(String path);
  void go(String? redirect);
}
```
- UI and services navigate only through `context.get<AppRouter>()` / a `context.router` extension; the `go_router` implementation stays in `lib/router/`.

### 4.5 Storage and encoding abstractions
| Primitive | Contract |
|---|---|
| `MapEncoder<T>` / `MapDecoder<T>` / `MapCoder<T>` | `toMap(T)`, `fromMap(Map)`, with `decode(dynamic)` (null-safe) and `decodeList`/`encodeList` extensions |
| `MapEncodable` | object exposes `toMap()` via its `coder` |
| `PaginatedList<T>` | `items`, `hasMore`, `total`; `PaginatedListCoder<T>` maps JSON keys `items`, `has_more`, `total` |
| `StorageFactory` | `make<K, T>(StorageConfiguration)` creates a named store; storage is encrypted on native and version-aware |
| `StorageConfiguration` | `name`, `version` (mismatch clears the store), `inMemory` (ephemeral), `encrypted` |
| `Storage<K, T>` | async `get`/`put`/`putAll(values, deleteMissed:)`/`deleteAll`/`find`/`clear`; streams `subscribe(key:)`; `getSyncCollection`; `flush` |
| `StorageSyncCollection<K, T>` | synchronous `get`, `getKeys`, `count`, `containsKey`; `ProxyWrapper` adapts a dynamic collection by decoding values |
| `ValueEvent<K, T>` | `key`, `value`, `deleted` emitted by storage subscriptions |
| `subscribeAll(debounceDuration:)` | stream of full maps after debounced changes |

### 4.6 Network, errors and snapshots
| Primitive | Contract |
|---|---|
| `APIException` | `errorCode` (HTTP status, or `formatExceptionCode = 0`, `ioExceptionCode = 1`, `httpException = 2`, `timeoutException = 3`), `body`, `errors: List<APIError>?`, `request`, `verbose` message |
| `APIError` | `code`, `description`, `key`, `args`; `verbose` prefers description |
| `UnauthorizedException` | thrown when auth cannot be recovered; global handler signs the user out |
| `HttpRequestFactory` | builds `http.Request`: base URL, JSON UTF-8 body, base headers builder, then request signer |
| `HttpRequestPerformer` | sends with timeout (default 50 s); maps HTTP ≥400, IO/format/timeout/client errors to `APIException` |
| `BaseAPI` / `AuthenticatedAPI` | `get/post/put/patch/delete` helpers; authenticated variant signs requests, refreshes expired sessions once (shared single-flight completer), retries max 3 attempts |
| `AppError` | `code`, `description`; construct from `APIException` via `AppError.fromApiException(e)` |
| `ObjectState` | `loading`, `error` |
| `Snapshot<T>` | `object`, `state`; `initialLoading`, `initialError` helpers |

- A 401 response with an expired-session error code triggers one refresh, then retries; other 401s raise `UnauthorizedException`. Match the backend's error-code convention (e.g. `<DOMAIN>.<REASON>`) and keep it centralized in the base API/global handler.

---

## 5. Bootstrap and dependency injection

### 5.1 Composition root (`lib/main.dart`)
Startup order **MUST** be:
1. Create the DI container.
2. Run the app inside a guarded zone that forwards uncaught errors to the global exception handler.
3. Initialize bindings and external SDKs (e.g. Firebase) before DI construction if DI needs them.
4. Register everything in `buildDependencies(container)`.
5. Sequentially await hard prerequisites: device/package info, secure-storage/session keys, storage factory init, preferences prefetch.
6. Initialize native SDKs that are not DI-managed.
7. Register parallel-prefetch services with `PrefetchManager` and `await prefetch()`.
8. Await remaining blocking prefetch (e.g. current-user profile).
9. Install the global exception handler.
10. `runApp(DependencyHolder(container, child: const App()))`.
11. Start services that require a running app/push registration after `runApp`.

Rules:
- Storage factory initialization **MUST** finish before any service/store accesses data.
- Services that read from a `late` sync collection **MUST** be prefetched before their sync getters are called.
- Do not initialize stores or read preferences lazily inside widgets.
- Register each prefetch service once.

### 5.2 Registration (`lib/logic/dependencies/builder.dart`)
All bindings live in one function; nothing is registered elsewhere.
```dart
void buildDependencies(Injector injector) {
  injector.map((injector) => FlavorConfig.fromEnv(), isSingleton: true);

  injector.map<StorageFactory>(
    (injector) => HiveStorageFactory(),
    isSingleton: true,
  );

  injector.map<FooApi>(
    (injector) => FooApiImpl(
      requestFactory: injector.get(),
      requestPerformer: injector.get(),
      authClient: injector.get(),
    ),
    isSingleton: true,
  );

  injector.map(
    (injector) => FooService(
      api: injector.get(),
      storageFactory: injector.get(),
    ),
    isSingleton: true,
  );

  injector.map(
    (injector) => FooControllerFactory(fooService: injector.get()),
  );
}
```
Rules:
- Use **named `required` constructor parameters** everywhere and store them in private final fields.
- Register abstractions by interface type: `injector.map<FooApi>(...)`, `injector.map<StorageFactory>(...)`, `injector.map<ConnectivityService>(...)`.
- Use `isSingleton: true` for services, API clients, storage factories, router, global stores, thread-safe clients. Omit it for controller factories and short-lived helpers.
- Resolve dependencies inside mapping closures with `injector.get()` (lazy), never construct graphs manually.
- Widgets resolve only `DependencyResolvable` types via `context.get<T>()`: controller factories, router, theme manager, capability interfaces (`HapticFeedback`, `UriOpener`, `ReviewRequester`, `AppUpdater`), app-config service, etc. Services are injected into factories, not fetched ad-hoc in widgets.
- Controller factories **MUST** implement `DependencyResolvable` and expose `make(...)` returning a fresh controller.
- No static/global singletons outside this container.

### 5.3 Prefetch contract
- `prefetch()` **MUST** be idempotent and safe to await once during startup.
- A service's `prefetch()` **MUST** complete before any synchronous collection read (`getSyncCollection()`) or stream set-up that relies on `late` fields.
- Clean up in `dispose()` whatever constructor/prefetch attached (streams, observers, subjects).

---

## 6. Controllers and state

### 6.1 Factory + controller template
```dart
class FooControllerFactory implements DependencyResolvable {
  final FooService _fooService;

  FooControllerFactory({required FooService fooService}) : _fooService = fooService;

  FooController make({required String id}) {
    final controller = FooController._(_fooService);
    controller.init(id);
    return controller;
  }
}

class FooController extends SafeChangeNotifier with UIErrorMixin {
  final FooService _fooService;

  FooController._(this._fooService);

  bool _loading = false;
  bool get loading => _loading;

  FooModel? _item;
  FooModel? get item => _item;

  AppError? _error;
  AppError? get error => _error;

  StreamSubscription<FooModel?>? _subscription;

  void init(String id) {
    _subscription = _fooService.subscribe(id).listen((item) {
      _item = item;
      notifyListeners();
    });
    refresh();
  }

  Future<void> refresh() async {
    _error = null;
    _loading = true;
    notifyListeners();
    try {
      _item = await _fooService.fetchCurrent();
    } on APIException catch (e) {
      if (_item == null) {
        _error = AppError.fromApiException(e);
      } else {
        this.showError(e.verbose);
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
```
Rules:
- One `*_controller.dart` per feature containing `XControllerFactory` + `XController`; private named constructor `._(...)`; factory is the only creation path.
- Controllers **MUST** extend `SafeChangeNotifier`.
- State fields are private with getters; commands are public methods. Don't expose mutable collections.
- UI-only view models (`XViewModel`, `XPolicy`, view rows) live next to the controller in the controller file.
- No `BuildContext`, `Widget`, `Navigator`, `ScaffoldMessenger`, `Theme` in controllers.
- Localized text that the controller computes **MUST** be returned as a localizable value (`ILocalized`/`Localized`, §13), not a resolved string.
- Controller → view callbacks (e.g. `onSuccess`, `showDuplicationInfoWithDetails`) are assigned by the screen/parent, not constructed inside the controller.
- Escape hatch for controllers that own child controllers: the parent disposes children explicitly.

### 6.2 Binding controllers in screens
Create screen-local controller:
```dart
ChangeNotifierProvider(
  create: (context) => context.withErrorHandling(
    context.get<FooControllerFactory>().make(id: id),
  ),
  child: Builder(builder: (context) {
    final loading = context.select((FooController c) => c.loading);
    // ...
  }),
)
```
Pass a parent-owned/passed controller:
```dart
ChangeNotifierProvider.value(
  value: context.withErrorHandling(controller),
  child: ...,
)
```
Rules:
- `withErrorHandling(controller)` injects the `showError` callback from `UIErrorMixin`; **MUST** be called before any `showError` use (the provider's `create` or `.value` is the right place).
- Read narrow slices with `context.select((Controller c) => ...)`; call methods with `context.read<Controller>()`. Wrap each reactive subtree in its own `Builder`.
- Do not use `Consumer` or `context.watch`; standardize on `Builder` + `select`/`read`.
- `ChangeNotifierProvider(create:)` owns and disposes the controller. Controllers passed via `.value` are owned by their parent.

### 6.3 Mixins
| Mixin | Responsibility | Rules |
|---|---|---|
| `UIErrorMixin` | Declares `void Function(String) showError`, bound from `BuildContext` | Bind via `context.withErrorHandling(controller)` in the provider. Use for transient errors with data already on screen. |
| `PerformingMixin<Error extends Exception>` | Tracks in-flight commands per key: `performing`, `getPerforming(key)`; wraps async actions | `perform(() async { ... }, key: optionalKey)` sets the flag, notifies, catches `Error` (use `APIException`), calls `showError`, returns `PerformResult<T>(value, success)`. Check `result.success` instead of re-catching. Disable buttons via `performing`/`getPerforming(id)`. |
| `NotificationRequestControllerMixin` (optional module) | Periodic permission prompt via a request service | Assign the prompt callback from the screen. |
| Screen-size mixin (optional) | Debounced width changes for list offset recalculation | Call `adjustOffset()` after layout settles. |

### 6.4 Error and loading contract
- **Initial load failure** (no data displayed): set `AppError.fromApiException(e)` on the controller; screen renders the error state widget with retry.
- **Later failure** (data already visible): call `this.showError(e.verbose)` and keep showing stale data.
- **Expected domain failure** (e.g. duplicate resource): return a sealed result type (`FooResult` with success/failure variants) from the service/controller instead of throwing.
- **Recoverable offline actions**: queue the original `APIException.request` with an offline-retry service (§8.5).
- **Uncaught exceptions**: let the global handler report them (Sentry/Crashlytics in release, debug log in debug); never catch generic exceptions just to hide failures.
- Never display raw `Exception.toString()` to users.

### 6.5 Lifecycle rules
- Store every `StreamSubscription`, observer registration, `TextEditingController`, `FocusNode`, `ScrollController`, and `rxdart` subject you create, and release it in `dispose()` before `super.dispose()`.
- When listening to a service (`service.addListener(notifyListeners)`), remove the exact listener in `dispose()`.
- Guard async callbacks after await if they touch UI-bound state or context-dependent callbacks; `SafeChangeNotifier` protects `notifyListeners()` after dispose.
- Cancel timers and close subjects (`subject.close()`).

---

## 7. Services and persistence

### 7.1 Service rules
- One domain per service in `lib/logic/services/<domain>_service.dart`. Services are constructed once in the composition root as singletons.
- Services own domain logic + persistence + API calls. They never import Flutter UI.
- Extend `SafeChangeNotifier` when UI listens to service state; emit updates with `notifyListeners()`.
- Implement `Prefetch` if startup async setup is required; register in `PrefetchManager`.
- Mix in lifecycle observers (`WidgetsBindingObserver`) for refresh-on-resume; add in constructor, remove in `dispose()`.
- Expose immutable getters or typed `Stream`s. Compose reactive state with `rxdart` (`BehaviorSubject` for current value, `CombineLatestStream.combine2` for derived state, `debounceTime` for bursts).
- User-scoped data **MUST** be cleared on sign-out/account deletion by an explicit coordinator (e.g. `AuthService.signOut()`) calling each store's `clear()`.
- Use typed result classes for expected business failures; let `APIException` represent transport/backend errors.

### 7.2 Storage rules
```dart
storageFactory.make(StorageConfiguration(name: 'foo', version: '0'));
```
- **MUST** await `StorageFactory.init()` during bootstrap before any `make()` or storage access; it initializes the backing database and encryption key.
- **MUST** obtain stores only through the injected `StorageFactory` (never open Hive boxes/SharedPreferences directly in features).
- Use the factory defaults: encrypted on native, in-memory on web; set `inMemory: true` explicitly for caches/ephemeral state and opt out of encryption only when there is a concrete reason. Persist only what must survive restarts.
- **Bump `version` whenever the stored shape changes** — a version mismatch clears the store.
- Store plain JSON-like maps (`toMap()`) and decode via coders on read; do not store model objects directly.
- For writes of complete collections use `putAll(map, deleteMissed: true)` so removed items disappear.
- For sync reads, call `await storage.getSyncCollection()` inside `prefetch()`, optionally wrapped in `ProxyWrapper(collection, Model.coder.decode)`. Never touch a `late` sync collection before prefetch completes.
- Subscribe with `storage.subscribe(key:)` / `storage.subscribe()` / `subscribeAll(debounceDuration: ...)`; debounce list streams (100–200 ms).
- Secure storage (`flutter_secure_storage`, keys prefixed `@...`) is for secrets only: tokens, key material, device IDs. Never put those in regular stores/preferences.
- Preferences/counters/flags live in a `PreferencesService` with typed getters/setters and reactive key subscriptions (`PreferenceKey`-style). User-scoped preference keys must be included in bulk clear.
- Use explicit key namespaces/prefixes per app (e.g. `app.<name>....`) and keep them in one place.
- Keep box names short and constant; never derive them dynamically.

### 7.3 Cross-cutting stores (build as needed)
| Store | Responsibility |
|---|---|
| `PreferencesService` | typed app preferences, theme mode, onboarding flags, counters; sync collection after prefetch |
| `ObjectStateService` | per-object async operation state (`loading`/`error`) in memory; combine with model streams into `Snapshot<T>` |
| `LocalizedStringsService` (if backend returns translations) | cache server-localized strings keyed `"<entityId>:<language>"` |
| `RetryOfflineService` | persist failed requests and retry on resume / connectivity restored |
| `ConnectivityService` | expose a `ValueStream<bool> reachable` from `connectivity_plus`, updated on changes |

---

## 8. Networking, APIs and auth

### 8.1 API layer
```dart
abstract class FooApi {
  Future<Map<String, dynamic>> getFoo(String id);
}

class FooApiImpl extends AuthenticatedAPI implements FooApi {
  FooApiImpl({
    required super.requestFactory,
    required super.requestPerformer,
    required super.authClient,
  });

  @override
  Future<dynamic> getFoo(String id) => get('foo/$id');
}
```
- One API interface + implementation, registered as singleton. Services depend on the interface.
- Use relative paths (no leading slash) and snake_case query/body keys; omit null query parameters.
- Use `get/post/put/patch/delete` helpers from the base; **MUST NOT** call `http` directly from app services/screens or bypass signing/auth.
- Request factory adds base headers (app version, `Accept-Language` from current locale, etc.) and signs when required. Global headers belong in the composition root, not individual calls.
- Decode responses with model coders in the service layer; API methods may return raw maps for flexibility or typed results when convenient.
- Paginated endpoints use the standard envelope `{items, has_more, total}` decoded by `PaginatedListCoder`.

### 8.2 Error model
- `HttpRequestPerformer` maps: HTTP ≥400 → `APIException(errorCode: status, body: decodedBody)`; decode failure → `formatExceptionCode`; network/IO/client → `httpException`/`ioExceptionCode`; timeout → `timeoutException`.
- Backend error envelope for 4xx/5xx is a JSON body with `errors: [{code, description, key, args}]`; `APIException.errors` exposes them. Use `e.errors?.first.code` for domain branching (e.g. `PROFILE.*`), `e.verbose` for placeholder text.
- Non-401 failures **MUST NOT** trigger sign-out. 401 handling is owned by `AuthenticatedAPI` (single-flight refresh + retry, max 3 attempts, then `UnauthorizedException`).
- Global exception handler: ignore handled `APIException`/image-load errors in reporting, sign out on `UnauthorizedException`, capture uncaught errors in release only.
- Network failures that must succeed later (e.g. logout revocation) are queued via the offline retry service; retries run on app resume and connectivity restoration; drop permanently rejected requests (e.g. 401) from the queue.

### 8.3 Auth module (when the app needs accounts)
- Keep auth in a dedicated `AuthService` (`SafeChangeNotifier`, implements `Prefetch`) holding the current user/session; expose `currentUser`, `signIn*`, `signOut`, `deleteAccount`.
- Store credentials/keys only in secure storage; encode structured secrets explicitly (e.g. serialize → base64).
- Request signing: inject a `RequestSigner` implementation into the request factory; the authenticated base adds the required auth headers and refreshes/re-signs on expiry.
- Sign-in flow: authenticate → persist session → set up dependent services (profile, chat, sockets, push token, permissions) → `notifyListeners()`. Sign-out flow: tear down sockets → clear user-scoped services/preferences → clear session → best-effort server revoke (queued if offline) → `notifyListeners()`.
- The app shell should switch between auth and main flows by watching auth state (see §12.4).

### 8.4 Security rules
- Never log tokens, secrets, private keys, mnemonics or full sensitive request/response bodies.
- Never hardcode API keys, signing secrets, Sentry DSNs or environment URLs in app code; inject via `--dart-define`/build config and keep release credentials out of the repo.
- TLS endpoints only; keep certificate/transport configuration in one place.
- Do not bypass API interfaces/signing per feature for convenience.

### 8.5 Offline retry (optional module)
- Queue failed `http.Request`s as serializable data (method, url, headers, body) with stable IDs; retry sequentially on resume/connectivity; delete on success; delete permanently on auth failure; leave on transient failure for later.

---

## 9. Models, serialization and pagination

### 9.1 Model template
```dart
class Foo implements MapEncodable {
  final String id;
  final String title;
  final int? optionalValue;

  const Foo({required this.id, required this.title, this.optionalValue});

  static const coder = _FooCoder();

  @override
  Map<String, dynamic> toMap() => coder.toMap(this);

  Foo copyWith({String? id, String? title, int? optionalValue}) => Foo(
    id: id ?? this.id,
    title: title ?? this.title,
    optionalValue: optionalValue ?? this.optionalValue,
  );
}

class _FooCoder implements MapCoder<Foo> {
  const _FooCoder();

  static const kId = 'id';
  static const kTitle = 'title';
  static const kOptionalValue = 'optional_value';

  @override
  Foo fromMap(Map<String, dynamic> map) => Foo(
    id: map[kId] as String,
    title: map[kTitle] as String,
    optionalValue: map[kOptionalValue] as int?,
  );

  @override
  Map<String, dynamic> toMap(Foo value) => {
    kId: value.id,
    kTitle: value.title,
    if (value.optionalValue != null) kOptionalValue: value.optionalValue,
  };
}
```
Rules:
- Immutable `final` fields, named `required` parameters, `const` constructor where possible, `copyWith` for updates.
- One `static const coder` + private `_XCoder implements MapCoder<X>` per model. JSON keys are snake_case constants `kCamelCase`; domain keys follow the backend contract exactly.
- Decode via `Model.coder.decode(raw)` / `decodeList(raw)`; nested models use their own coders.
- Models used in paginated lists implement:
  - `Identifiable<String>` (or equivalent `id`) and `PaginatedIdentifiable` (`essenceId` string identity for dedupe/out-of-order).
  - `CreatedIdentifiable` (`created` epoch seconds) when lists sort newest-first.
- Add manual `==`/`hashCode` only where equality semantics matter; do not add equality codegen.
- No Flutter/UI behavior inside models except tiny computed helpers (e.g. `avatarModel`).
- **Why hand-written coders:** `json_serializable` does not model generic types/interfaces cleanly (`PaginatedList<T>`, shared `MapCoder<T>` contracts, `static const coder` composition), and explicit snake_case key constants make serialization predictable, greppable and easy for an AI agent to extend. Boilerplate is an accepted cost — do not switch to `json_serializable`/`freezed` without a project-level decision.

### 9.2 Pagination
Core base classes:
- `PaginationDataSource<T>`: `Future<PaginatedList<T>> fetchNext(String? lastId, int limit, dynamic args)`.
- `BasePaginatedController<T extends PaginatedIdentifiable> extends SafeChangeNotifier`:
  - fields/getters: `hasMore`, `loadingMore`, `loading`, `initialLoading`, `initialError`, `fetchedCount`, `outOfOrderData`;
  - protected `paginatedData`, `setLatestTs()`, `setArgs(...)`, `processData(items)` hook (e.g. bulk-fetch related profiles);
  - `reload()`, `loadNext()`, `clean()`, `handleError(e)` (initial `AppError` vs `showError(e.verbose)`), `addToOutOfOrder(item)`, `extractFromOutOfOrderIfNeed(items)`.
  - Uses completers to prevent duplicate concurrent loads; clears flags and notifies in `whenComplete`.
- `BaseCreatedSortedPaginatedList<T extends CreatedIdentifiable>`: merges fetched + out-of-order items, sorts by `created` descending, exposes `sortedData`, and implements `PaginatedListController<T>`.

Controller side:
- Each paginated controller gets a private `_XDatasource implements PaginationDataSource<X>` in its controller file delegating to the service.
- Call `loadNext()` on creation; cancel realtime subscriptions in `dispose`; on websocket/push updates either update an existing item or `addToOutOfOrder`, then rebuild/sort.
- For full reloads, reset state safely so stale in-flight results are ignored (`Completer` checks like the base controller).

UI side:
- `SliverPaginatedList<T, Controller extends PaginatedListController<T>>` (or equivalent) handles: initial error state with retry, initial loading widget, empty state, list items, trailing loading indicator / "load more" button.
- Pass `controller`, `dataWidgetBuilder(context, index, item)`, empty-state text/emoji, initial-loading builder; use `context.select` inside.

---

## 10. Realtime, push and background work (optional modules)

- **Websocket topics:** wrap the socket client in a `TopicSubscriber` abstraction (`subscribeToTopic(topic, event, handler)`, `unsubscribeFromTopic`). Build typed streams with an extension: `subscribeTo<T>(topic, events, coder)` emitting `EventValue<T>(value, id, deleted)`; events are `update`/`delete`/`insert`/`replace`. Unsubscribe on stream cancel. Feature services subscribe, decode, update local storage/state, and keep caches consistent.
- **Push notifications:** a `PushService` parses payloads into typed `Payload`s, routes background taps through `AppRouter`, and exposes `registerPushHandler` / `unregisterPushHandler` for foreground events. Handlers return whether they consumed the payload. Feature controllers register in init and unregister in dispose.
- **Burst coalescing:** combine resume, connectivity-restored and push signals into a debounced `PublishSubject`/`Stream` and perform one refresh (e.g. message pull) instead of one per event.
- **Lifecycle refresh:** services that refresh on foreground implement `WidgetsBindingObserver.didChangeAppLifecycleState` for `resumed`.
- **Global listener ownership:** long-lived listeners (connectivity, push, app resume) SHOULD be started at app/service level, not from a tab controller that can be recreated. If a controller starts one, it must clean up symmetrically and must not dispose a shared singleton.

---

## 11. Routing and navigation

- Maintain one `Routes` class with static route-name constants and argument-key constants (`Routes.rFoo`, `Routes.kId`, ...). Never inline route strings.
- Each screen has a `PageBuilder` implementation that receives a `RouteComponent(name, args)` where `args` is `Map<String, String>` merged from path+query params, and returns a page:
  - `DefaultPage` for standard full-screen pushes;
  - `AdaptiveModalPage` for modals: bottom sheet on phones, centered dialog on wide screens (`context.isWide`), configurable `maxHeightCoefficient` and `barrierDismissible`.
- Register page builders as constants in the `Routes` class and wire them in the router implementation (`goRoute(path, name:, children: [...])`) under the main shell route. Path params/query params become string args; parse optional typed args with a helper (`int.tryParse(...) ?? default`), never cast blindly.
- Navigation API:
  - from widgets: `context.router.pushNamed(Routes.rFoo, queryParameters: {Routes.kId: id})`, `context.router.go(link)` for deep links, `context.router.replace(path)`;
  - pop with `Navigator.of(context).pop()`;
  - from services/controllers (no context): inject an `AppRouter` or a navigation callback abstraction.
- Deep links / push taps **MUST** go through `AppRouter` (never a direct `GoRouter` instance outside `lib/router/`).
- Modal navigation returns values via `Navigator.pop(result)`; full-screen pushes that need results use the router's `pushNamed<T>`.
- A route guard/update wrapper can live in the root page builder (e.g. force-upgrade overlay) without leaking into every screen.

---

## 12. UI, design system and theme

### 12.1 Screen template
```dart
class FooScreen extends StatelessWidget {
  final String id;
  const FooScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => context.withErrorHandling(
        context.get<FooControllerFactory>().make(id: id),
      ),
      child: Builder(
        builder: (context) {
          final item = context.select((FooController c) => c.item);
          final error = context.select((FooController c) => c.error);
          final loading = context.select((FooController c) => c.loading);
          return Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  AppTopBar(
                    leading: BackIconButton(),
                    title: Text(context.l10n.fooTitle),
                  ),
                  Expanded(
                    child: /* RefreshableScrollView / CustomScrollView with slivers */,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
```
Rules:
- Prefer `StatelessWidget` + controller provider. Use `StatefulWidget` only for local animation/Focus/TextEditingController not owned by a controller.
- Use design-system shell components (`AppTopBar`, `BackIconButton`/`CloseButton`/`NavIconButton`) rather than raw `AppBar` so screens stay consistent.
- Structure with `SafeArea`, `Column`/`CustomScrollView` + slivers. Use `Row`/`Column` `spacing` rather than manual spacers.
- Screens **MUST NOT** instantiate services, call APIs or access storage directly.

### 12.2 Design system widgets to provide
Build these in `lib/widgets/` (names are project choices; the reference names are in §18):
- **Surfaces**: `AppTopBar`, card widget backed by a `ThemeExtension` color list (`colorIndex` modulo palette), dashed divider, container/avatar, skeleton/shimmer placeholders.
- **Buttons** (theme-consistent SVG icon button, nav buttons, add/primary button): all use theme corner radius/splash/min sizes; no ad-hoc `ElevatedButton` styling in screens.
- **States**: `LoadingWidget`, `FetchedObjectErrorWidget.fromError(error, retry)` (maps status codes 403/404 to friendly copy, other errors to description + retry), `SliverLoadingList` skeleton, `SliverFillRemainingWithNoData(content, emoji)`, `SliverFillRemainingWithError(error, onRetry)`.
- **Scrolling**: platform-aware `RefreshableCustomScrollView` (iOS/macOS `CupertinoSliverRefreshControl`, others `RefreshIndicator`, web-safe), `SliverPaginatedList`, pinned sliver header delegate, collapse-animating tab header.
- **Feedback helpers**:
  - `showInfo(context, message, [title])`, `showInfoWidget(context, widget, [title])`
  - `showError(context, error, [title])` — checks `context.mounted`, shows modal bottom sheet
  - `areYouSure(context, actionName, {body, actionColor, title}) -> Future<bool>` (`false` on dismiss)
  - `InfoBottomSheet(body, title, {emoji, primaryButton, secondaryButton, safeAreaTop})`
- **Context extensions** (`lib/widgets/build_context_extensions.dart`): `context.theme`, `context.isWide` (> 600), `context.width/height`, `context.flexMobileSize(min, max)`, `context.withErrorHandling(controller)`, `context.router`, `showError/showInfo`, `UIErrorMixin`, plus `context.l10n` in the l10n extension.
- **Formatting/extensions** (`lib/logic/extensions.dart`): list safe-get, date/time formatting with localized "just now"/"minutes ago", color hex parsing, platform-conditional helper, string casing.

Rules:
- Use the design-system widgets/helpers; do not re-implement modals, error views, loading spinners or card styling per screen.
- Every async screen renders four states: initial loading, initial error with retry, empty state, content (with pull-to-refresh where appropriate). Use `LoadingWidget`/skeletons and the standard sliver helpers so states look identical across features.
- Do not use raw `showModalBottomSheet` with custom chrome when `InfoBottomSheet`/`areYouSure`/`showInfo` can express it.
- Icons/illustrations come from generated asset accessors (`Assets.vector.x`, `Assets.images.x`), never string paths.

### 12.3 Theme and styling
- `ThemeManager` (`SafeChangeNotifier`, `DependencyResolvable`): owns `lightTheme`, `darkTheme`, `ThemeMode mode`; persists mode via `PreferencesService`; provided once at app root; watched via `context.select` for `themeMode`.
- Define raw palette colors only in light/dark token classes; map them with a brightness helper (`awareValue(light:, dark:)` / `aware(light:, dark:)`). No hex `Color(0x...)` in feature widgets.
- Build a full `TextTheme` with one font family per app; widgets use `Theme.of(context).textTheme.*`.
- Component styling that is reused **MUST** be a `ThemeExtension` (`CardColorsTheme`, `SkeletonTheme`, `IconButtonTheme`, `LeaveButtonTheme`, ...), implemented with `copyWith`/`lerp` and registered for both brightnesses. Widgets read extensions from `Theme.of(context).extension<T>()!`.
- Theme includes button shapes (rounded pills, zero/minimal elevation), `InputDecorationTheme` (filled rounded fields), `SnackBarTheme`, `CheckboxTheme`, `IconButtonTheme` — screens should get consistent controls by default.
- App root configures `MaterialApp.router` with `themeMode`, `theme`, `darkTheme`, `localizationsDelegates`, `supportedLocales`, `routerConfig`, app title via l10n, and a global tap-to-unfocus wrapper.

### 12.4 App shell and auth gate (if needed)
- Root shell screens watch auth/session state and render sign-in vs. main flow (e.g. `AnimatedSwitcher` between `SignInScreen` and `HomeScreen`) without manual navigation on login/logout.
- Main tabs keep controllers owned by a parent controller (`HomeController`) or by each tab widget; dispose owned child controllers on parent dispose.

### 12.5 Responsive and RTL
- `context.isWide` threshold 600 px; use adaptive modal behavior and constrain content width on wide screens.
- Use `flexMobileSize` for size interpolation across 320–428 px phone widths; use `MediaQuery` padding for bottom safe areas in sheets.
- Test across every supported locale including RTL (Arabic). User identifiers/addresses/nicks keep `textDirection: TextDirection.ltr` in RTL layouts.

---

## 13. Localization

- All user-visible strings go through `context.l10n.<key>` (extension over generated `AppLocalizations`). Controllers cannot use context: return `ILocalized` / `Localized` values and resolve with `value.getLocalized(context.l10n)` in the screen:
```dart
abstract class ILocalized { String getLocalized(AppLocalizations l10n); }
class Localized implements ILocalized {
  final String Function(AppLocalizations) fn;
  const Localized(this.fn);
  @override
  String getLocalized(AppLocalizations l10n) => fn(l10n);
}
```
- ARB workflow:
  1. Add key + `@key` metadata (description, placeholders/examples) to the template `app_en.arb`.
  2. Add the same key to every other locale ARB with a translation or English fallback text.
  3. Run `flutter gen-l10n` (config in `l10n.yaml`: `arb-dir: lib/l10n`, template `app_en.arb`, output `app_localizations.dart`).
  4. Use `context.l10n.key` or `Localized((l10n) => ...)`.
- Keep the locale list in one place (`App`'s `supportedLocales`). If services need the current language (API headers, cached translations), expose it through a `LocaleHolder` updated by the app shell from `Localizations.localeOf(context)`.
- Server-provided translations: cache in a localized-strings service keyed by entity id + language, fetch on save, resolve with current locale.
- **MUST NOT** edit generated `app_localizations*.dart` by hand. **MUST NOT** hardcode new user-facing strings in widgets/controllers.
- Disable/re-enable no text: dates/time should use localized messages (`timeago` locale messages) or `intl` patterns; not hardcoded English month names where avoidable.

---

## 14. Platform capabilities and configuration

### 14.1 Capability pattern
For each platform-touching feature (haptics, URL opening, store review, updater, permission flows, sharing):
```
lib/logic/<capability>/
  <capability>.dart       # abstract interface/class implements DependencyResolvable
  <capability>_io.dart    # native implementation
  <capability>_web.dart   # optional web implementation
```
- Register the implementation in `buildDependencies` (`injector.map<Interface>((injector) => Impl())`).
- Resolve via `context.get<Interface>()` in widgets or inject into factories; UI depends only on the interface.
- Branch on `Platform`/`kIsWeb` inside implementations (or a shared adaptive widget), not in screens. Use shared `platformConditional(...)` helper for simple cases.

### 14.2 Configuration and builds
- Configuration comes from compile-time defines (`--dart-define`) wrapped in a `FlavorConfig.fromEnv()` value object (`baseUrl`, `socketUrl`, signing secret/ids as needed). **MUST NOT** hardcode environment URLs/secrets in source.
- Keep per-environment exports in `scripts/export_<env>_env.sh`; build/release scripts source the env file before invoking Fastlane (`android/fastlane`, `ios/fastlane`). Provide a `Makefile` with `gen`, `sentry`, `run_build`.
- Device/package info (`PackageInfo`, device info, persistent device ID) belongs in an `InfoService` prefetched at startup; never call plugins directly from feature code.
- App update gating (optional): fetch remote minimum version config, persist, compare with `PackageInfo`, expose a stream that a wrapper widget shows as a blocking upgrade sheet.

---

## 15. Recipes and checklists

### 15.1 New project scaffold order
1. `flutter create --org <org> <app>`; set app name/version in `pubspec.yaml`; enable `flutter_lints`, `generate: true`.
2. Add dependencies: `provider`, `rxdart`, `flutter_simple_dependency_injection` (or the project's DI), `go_router`, storage choice (`hive_flutter` + secure storage), `map_coding`-style serialization (or implement core coders), `intl`, `flutter_localizations`, `flutter_gen_runner` + `build_runner` (dev), `flutter_svg` if using SVGs, and only the modules you need (§15.9/§19).
3. Add `lib/core/` (or core package) with the primitives from §4: `SafeChangeNotifier`, `Prefetch`/`PrefetchManager`, `DependencyResolvable`/`DependencyHolder` + `context.get`, `AppRouter`, `MapCoder`/`MapEncodable`/`PaginatedList`, `Storage` abstraction + implementation, request factory/performer/base APIs + `APIException`/`APIError`/`UnauthorizedException`, `AppError`/`ObjectState`/`Snapshot`.
4. Create `lib/theme.dart` with color tokens for light/dark, `TextTheme`, core `ThemeExtension`s and `ThemeManager`.
5. Create `l10n.yaml` + `lib/l10n/app_en.arb` with at least `appTitle`; add `lib/l10n/build_context_l10n_extension.dart` (`context.l10n` + `ILocalized`/`Localized`); run `flutter gen-l10n`.
6. Create `lib/widgets/` design-system basics: `BuildContext` extensions (`theme`, `isWide`, `withErrorHandling`, `router`), `UIErrorMixin`/`showError`/`showInfo`/`areYouSure`/`InfoBottomSheet`, `LoadingWidget`, error/empty sliver widgets, `AppTopBar`, nav buttons, card.
7. Create `lib/router/`: `Routes` constants, `PageBuilder`s, `AppRouterGoImpl` + default GoRouter with one root route (`/`).
8. Create `lib/logic/dependencies/builder.dart`, `lib/app.dart`, `lib/main.dart` (error zone, DI, prefetch, `DependencyHolder`, `MaterialApp.router`).
9. Implement the first vertical slice: one feature with screen + controller + service + model + API + storage if needed, including loading/error/empty states and l10n keys.
10. Add tests for controllers/services (unit) and one widget smoke test; set up `flutter analyze` + `dart format --set-exit-if-changed` as gates.
11. Add scripts/Fastlane/defines (`scripts/export_*_env.sh`, `FlavorConfig`) when a backend/environment exists.
12. Add optional modules only when required (§19): auth, realtime, push, offline retry, chat/E2E, etc.

### 15.2 Add a feature/screen
1. Add service/API/model work if needed (§15.3–15.4).
2. Create `lib/screens/<feature>/<feature>_controller.dart`: `XControllerFactory implements DependencyResolvable` + `XController extends SafeChangeNotifier with UIErrorMixin` (+ `PerformingMixin<APIException>` for commands).
3. Create `lib/screens/<feature>/<feature>_screen.dart` with provider + `Builder` + `context.select`/`read`; use design-system widgets and `context.l10n`.
4. Add route/arg constants to `Routes`; add a `PageBuilder` (`DefaultPage` or `AdaptiveModalPage`); register it under the root route in the router; expose the builder as a static constant.
5. Register `XControllerFactory` in `buildDependencies`.
6. Add l10n keys to all ARB files; run `flutter gen-l10n`.
7. Implement loading, error-retry, empty and content states; verify `withErrorHandling` is bound.
8. Add unit tests for controller logic and any tricky service behavior.

### 15.3 Add an API endpoint + model
1. Add method to the API interface and implement in the API implementation (`get/post/put/patch/delete`, relative path, snake_case keys).
2. Add/reuse a model implementing `MapEncodable` with static `coder` + private coder class.
3. Call the API from the owning service; decode with `coder.decode` / `PaginatedListCoder`; persist raw maps with the storage factory if cached.
4. Expose typed getters/streams; handle `APIException` per §6.4/§8.2.
5. Register new API/service singletons in `builder.dart`; add prefetch/clear hooks if needed.

### 15.4 Add a service or persisted store
1. Create `lib/logic/services/<domain>_service.dart` (or in core if generic); inject `Api`, `StorageFactory`, `PreferencesService`, etc.
2. Choose a box name + `version`; bump version on shape changes; prefer in-memory for ephemeral.
3. Implement `Prefetch` for sync collections/setup; register in `PrefetchManager` (`main.dart`) and as singleton (`builder.dart`).
4. Emit changes via `notifyListeners()` and/or typed streams; cancel subscriptions in `dispose()`.
5. Clear user-scoped stores on sign-out/deletion via the auth coordinator.

### 15.5 Add a paginated list
1. Add a private `PaginationDataSource<T>` in the controller file delegating `fetchNext` to the service.
2. Extend `BaseCreatedSortedPaginatedList<T>` (or `BasePaginatedController<T>`), pass the page size (e.g. 10), call `loadNext()` on creation, cancel realtime subscriptions in `dispose`.
3. Process realtime/out-of-order updates via `addToOutOfOrder` + `rebuildSorted()`/`handleUpdate`.
4. Render with `SliverPaginatedList` and the standard data/empty/loading widgets.

### 15.6 Add a localized string
1. Add key + metadata to `app_en.arb`; add key (translation or English fallback) to every other locale ARB.
2. Run `flutter gen-l10n`; use `context.l10n.key` or `Localized((l10n) => l10n.key)`.

### 15.7 Add a platform capability
1. Define the interface in `lib/logic/<capability>/<capability>.dart` implementing `DependencyResolvable`.
2. Implement `<capability>_io.dart` (and `_web.dart` if needed).
3. Register in `builder.dart`; resolve via `context.get<Interface>()` or inject into a factory.

### 15.8 Add an asset or font
1. Place SVG in `assets/vector/`, raster in `assets/images/`; declare folders in `pubspec.yaml`.
2. Add font family files and family declaration if needed.
3. Run `make gen` / `flutter pub run build_runner build`; use generated `Assets.*` / `FontFamily.*`.

### 15.9 Add a realtime/push listener
1. Subscribe through `TopicSubscriber`/push service abstractions with typed coders.
2. Update local storage/state in the subscription handler; coalesce bursts with debounce.
3. Register foreground push handlers in init and unregister in dispose; background navigation via `AppRouter`.
4. Prefer app/service-level ownership for global listeners; never dispose shared singletons from feature controllers.

---

## 16. Naming, formatting and quality gates

- **Files:** `snake_case.dart`; `lib/screens/<feature>/<feature>_{screen,controller}.dart`; services `<domain>_service.dart`; models under `lib/logic/services/models/<model>.dart`; capability files `<capability>{,_io,_web}.dart`; shared widgets `lib/widgets/<name>.dart`.
- **Classes/members:** `PascalCase` classes; `camelCase` members; `_camelCase` private; factory classes `XFactory`; view models `XViewModel`; result types sealed (`XResult` → `XSuccess`, `XFailure`).
- **Constants:** `kCamelCase` for route args/JSON keys/global keys; `_kCamelCase` for private storage keys; route constants on `Routes` (`Routes.rFoo`); preference keys centralized in one class.
- **Imports:** dart, package, project imports; single barrel for shared core; `package:<app>/...` for app files (no relative cross-folder imports).
- **Style:** named `required` parameters everywhere; `final` fields; `const` constructors/widgets where possible; trailing commas; `Row`/`Column` `spacing`; `debugPrint` never `print`; keep lines ≤ 80 chars with `dart format`.
- **Generated files — never edit:** `lib/gen/*` (flutter_gen), `lib/l10n/app_localizations*.dart` (gen-l10n), `lib/firebase_options.dart`/FlutterFire output, any build_runner output. Regenerate instead.
- **Quality gates for changes:**
  - `flutter analyze` clean (stock `flutter_lints` is the minimum; AI-assisted projects SHOULD add an import-boundary check — a custom lint or a small CI script over `lib/` imports — to enforce §3 mechanically).
  - `dart format --set-exit-if-changed lib test`.
  - Unit tests for controllers/services with non-trivial logic; widget smoke test for a new screen; manual smoke test on device for platform integrations. AI-assisted development makes tests cheap — do not ship a new app with an empty `test/` directory. (RKZ's empty `test/` was a solo manual-startup trade-off, not an architectural preference.)
  - Verify loading/error/empty states and localization on all supported locales.
- **Logging:** `debugPrint` guarded or acceptable in debug; Sentry/Crashlytics in release only; never log secrets/tokens/PII.

---

## 17. Do / Don't quick reference

**Do**
- Register every dependency in one composition root; use named-parameter constructor injection.
- Create controllers via factories implementing `DependencyResolvable`; use private `._` constructors.
- Bind controllers with `context.withErrorHandling(...)`; use `UIErrorMixin`/`PerformingMixin`.
- Use `context.select` for narrow rebuilds and `context.read` for actions, inside `Builder`.
- Keep controllers UI-free; return `ILocalized`/`Localized` for localized values.
- Put persistence behind `StorageFactory` with `version`; use secure storage for secrets; prefetch before sync reads.
- Decode API/storage data via `MapCoder`s; use `PaginatedListCoder` for paged responses.
- Use `BasePaginatedController`/`BaseCreatedSortedPaginatedList` + `SliverPaginatedList` for paged lists.
- Use design-system widgets, theme tokens and `ThemeExtension`s; standard loading/error/empty states.
- Localize all text and keep all ARB files updated.
- Clean up subscriptions/listeners/controllers/observers in `dispose()`; call `super.dispose()`.
- Prefer `debugPrint`; keep dependencies minimal; test controllers/services.

**Don't**
- Don't construct services/APIs/storages in widgets or controllers directly.
- Don't call APIs, storage, or platform plugins from screens.
- Don't use bare `ChangeNotifier`, `Consumer`, or `context.watch`.
- Don't store `BuildContext` or widgets in controllers/services; don't navigate from controllers.
- Don't call `showError` without `withErrorHandling` binding.
- Don't hardcode colors, asset paths, route strings, environment URLs/secrets, or user-facing text.
- Don't edit generated files.
- Don't copy core primitives into the app package; don't add new state-management/serialization libraries.
- Don't log tokens, secrets, private keys or sensitive payloads.
- Don't inherit RKZ-specific product features or identifiers (§18.2) into a new app.

---

## 18. Reference implementation mapping (RKZ)

### 18.1 Generic concept → RKZ concrete
| Rule / primitive | RKZ implementation |
|---|---|
| Shared core package | `../lib` (`package:lib/lib.dart`, single barrel); router primitives in `../../router`; serialization in `../../map_coding` |
| State base / prefetch / DI types | `SafeChangeNotifier`, `Prefetch`, `PrefetchManager`, `DependencyResolvable`, `DependencyHolder`, `AppRouter` in `../lib/lib/src/services/*` and `../lib/lib/src/utils/*` |
| Composition root | `lib/main.dart`; all bindings in `lib/logic/dependencies/builder.dart` |
| Controller pattern | `lib/screens/<feature>/<feature>_controller.dart` (`AccountControllerFactory`/`AccountController`, `RoomControllerFactory`, ...) |
| Screen pattern | `lib/screens/<feature>/<feature>_screen.dart` |
| Error/perform mixins | `UIErrorMixin` + `showError`/`showInfo`/`areYouSure` in `lib/widgets/build_context_extensions.dart`; `PerformingMixin` in `lib/logic/performing_mixin.dart` |
| App services | `AuthService`, `ProfileService`, `IdeaService`, `RoomService`, `NotificationsService`, `PermissionsService`, `AppConfigService`, `ObjectStateService`, `PreferencesService`, `LocalizedStringsService`, `FCMService`, `NewMessageObserverService` in `lib/logic/services/`; `ChatService` etc. in `../lib/lib/src/chat/` |
| API/network | `IRkzAPI`/`RkzAPI` in `lib/logic/services/api.dart`; `BaseAPI`/`AuthenticatedAPI`/`HttpRequestFactory`/`HttpRequestPerformer` in `../lib/lib/src/network/network.dart`; `RkzRequestSigner` in `lib/logic/services/request_signer.dart`; `AuthClient` in `../lib/lib/src/network/auth_client.dart` |
| Storage | Hive `StorageFactory`/`HiveStorageFactory`, `StorageConfiguration`, `StorageSyncCollection`, `ProxyWrapper`, `ValueEvent` in `../lib/lib/src/repository/hive/*`; `HiveEncryptionManager` uses `flutter_secure_storage` key |
| Models/coders | `lib/logic/services/models/*` (`Idea`, `Profile`, `RoomDescription`, `Notification`, ...); `MapEncodable`/`MapCoder`/`PaginatedListCoder` in `../../map_coding` |
| Snapshots/objects | `Snapshot`, `ObjectState`, `AppError` in `../lib/lib/src/services/snapshot.dart`; `ObjectStateService` in app |
| Pagination | `BasePaginatedController` in `lib/logic/base_paginated_controller.dart`; `BaseCreatedSortedPaginatedList` in `lib/logic/sorted_paginated_controller.dart`; `SliverPaginatedList` in `lib/widgets/sliver_paginated_list.dart` |
| Routing | `Routes` + `PageBuilder`s in `lib/router/router.dart`; `AppRouterGoImpl` in `lib/router/go_router.dart`; `DefaultGoRouterImplementation` in `lib/router/default_rkz_router.dart` (uses `Routes.rMain` = `/`) |
| Theme | `ThemeManager` + `_DefinedLightColors`/`_DefinedDarkColors` + `BrightnessExtension` in `lib/theme.dart`; extensions `RkzCardTheme`, `RoomLeaveButtonTheme`, `SkeletonTheme`, `SvgButtonTheme`, `AddButtonTheme` in `lib/widgets/*` |
| Localization | `lib/l10n/app_{en,ru,id,ar,tr}.arb`; `build_context_l10n_extension.dart` (`context.l10n`, `ILocalized`/`Localized`); `LocaleHolder` in `lib/logic/services/locale_holder.dart` |
| Design system | `lib/widgets/`: `app_bar.dart` (`RkzAppBar`), `card.dart` (`RkzCard`), `nav_buttons.dart`, `svg_button.dart`, `info_bottom_sheet.dart`, `error_view.dart`, `slivers.dart`, `sliver_paginated_list.dart`, `loading_widget.dart`, `refreshable_custom_scroll_view.dart`, `avatar_widget.dart` |
| Platform capabilities | `lib/logic/haptic/`, `open_url/`, `review/`, `upgrade_action/` (`AppUpdater`/`AppUpdaterMobile` + `AppForceUpgrade` in `app_upgrader.dart`) |
| Optional realtime/push | `PhoenixChannelsService`/`TopicSubscriber` in `../lib/lib/src/services/`; `FCMService` + `NewMessageObserverService` in `lib/logic/services/`; payload routing to `Routes.rChat`/notification links |
| Offline/connectivity | `ConnectivityService`/`RetryOfflineService` in `../lib/lib/src/services/` |
| Chat/E2E module (product-specific) | `../lib/lib/src/chat/*` (`ChatService`, crypto, secure bundles) + `lib/screens/chat/` |
| Generated files | `lib/gen/assets.gen.dart`, `lib/gen/fonts.gen.dart`; `lib/l10n/app_localizations*.dart`; `lib/firebase_options.dart` |
| Build/config | `lib/flavor_config.dart` (`BASE_URL`, `SOCKET_URL`, `SIGNATURE_BLINDER`), `scripts/export_live_env.sh`, `scripts/build_{android,ios}.sh`, `Makefile`, Fastlane dirs |
| Global error handling | `GlobalExceptionHandlerService` in `lib/logic/services/global_exception_handler.dart` (Sentry in release, sign-out on `UnauthorizedException`) |

### 18.2 RKZ-specific — do not copy into a new app
- Product domain/features: ideas/vectors/matching, audio rooms/LiveKit, chat, secure bundles, air-gap flow, key-sign-in mnemonic backup, notifications surfaces.
- Branding and identifiers: app name/package `rkz`, `Rkz*` widget/API names, colors in `theme.dart`, `Ids`/`Urls`, App Store/Play IDs, `@rkz`/`app.rkz.*` storage key prefixes.
- Secrets/credentials: Sentry DSN, `SIGNATURE_BLINDER`, live env URLs (`api.rkz.app`, `socket.rkz.app`), `firebase_options.dart`, signing keys, server/API paths.
- Product dependencies: `flutter_airgap`, LiveKit fork, `aptos_core`/`poseidon`/crypto libraries, Phoenix/chat stacks — add equivalent capabilities only if the new app needs them.
- RKZ copy/translations and ARB keys.

### 18.3 Known deviations in RKZ (do not copy)
- Hardcoded English strings in `lib/widgets/error_view.dart` (`Permission denied`, `Not found`); use l10n in new code.
- Raw `context.pushNamed(...)` from `go_router` in `lib/screens/main/home/chats_tab/chats_tab.dart` instead of `context.router.pushNamed(...)`.
- Relative import across folders in `lib/screens/chat/chat_controller.dart`; use `package:<app>/...`.
- Debug-printing the FCM token in `lib/logic/services/fcm_service.dart`; never log tokens.
- Duplicated `Urls`/`Ids` between `lib/const.dart` and `upgrade_app_mobile.dart`; keep one config source.
- `NewMessageObserverService.listen()` started in `ChatsTabController` and disposed by it; prefer service-level ownership for global listeners.
- Non-English ARB files lag behind `app_en.arb`; add new keys to all locales.
- `test/` has no checked-in tests; new projects SHOULD include controller/service unit tests from the start.

---

## 19. Optional modules matrix

| Module | Include when | Core piece to build | Reference in RKZ |
|---|---|---|---|
| Auth/session | app has accounts | `AuthService` + secure credential store + `AuthenticatedAPI` signing/refresh + auth gate shell | `AuthService`, `AuthKeysStorage`, `AuthClient` |
| Preferences/flags | always (small) | `PreferencesService` with typed keys & reactive subscriptions | `PreferenceService`, `ThemeManager` |
| Localization | always (recommended) | ARB + `context.l10n` + `ILocalized` | `lib/l10n/` |
| Theming | always | `ThemeManager` + tokens + `ThemeExtension`s | `lib/theme.dart` |
| Offline retry | offline-tolerant writes | `RetryOfflineService` + `ConnectivityService` | `../lib/lib/src/services/retry_service.dart` |
| Push notifications | app needs remote pushes | `PushService` + payload routing + handler registry | `FCMService` |
| Realtime/websocket | live updates | `TopicSubscriber` + typed `EventValue` streams | `PhoenixChannelsService` |
| Chat/E2E | messaging product | chat service + persistence + crypto in core | `../lib/lib/src/chat/*` |
| App update gate | store-distributed app | remote min-version config + blocking overlay | `AppConfigService`, `AppForceUpgrade` |
| Design-system widgets | always | shell/buttons/states/feedback helpers | `lib/widgets/` |
