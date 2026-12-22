# app_template

A Flutter app generated from the architecture rule stack.

## Run

```bash
flutter pub get
flutter gen-l10n
flutter run
```

## Structure

- `lib/main.dart` — composition root (DI, storage init, prefetch, error zone).
- `lib/core/` — app-agnostic primitives: state base, DI holder, encoding, storage, network, pagination, routing.
- `lib/logic/` — DI builder, services, models and mixins.
- `lib/screens/` — feature screens and controller factories.
- `lib/widgets/` — design-system widgets and `BuildContext` extensions.
- `lib/router/` — route constants, page builders and router adapter.
- `lib/l10n/` — ARB files and localization helpers.
- `lib/theme.dart` — theme manager, color tokens and `ThemeExtension`s.

The `notes` feature is a sample vertical slice (local storage, paginated controller, modal create screen). Replace or remove it when adding your real features.

## Conventions

Follow the architecture rule stack:

- screens → controllers → services → API/storage;
- one DI composition root (`lib/logic/dependencies/builder.dart`);
- `SafeChangeNotifier` + controller factories; no `BuildContext` in controllers;
- `MapCoder` for models; `StorageFactory` for persistence; bump storage `version` on shape changes;
- all text via `context.l10n`; all colors/styles via theme tokens;
- dispose subscriptions/listeners/controllers.
