import 'package:app_template/core/state/prefetchable.dart';
import 'package:app_template/core/storage/storage.dart';
import 'package:flutter/material.dart' show ThemeMode;

/// Small key-value store for user preferences.
///
/// The storage key is prefixed with the package name; `bootstrap.sh` rewrites
/// it to the new app's package name.
class PreferencesService implements Prefetch {
  static const String kThemeModeKey = 'app_template.preferences.theme_mode';

  static const _storageName = 'preferences';
  static const _storageVersion = '1';

  final Storage<String, String> _storage;

  StorageSyncCollection<String, String>? _collection;

  PreferencesService({required StorageFactory factory})
    : _storage = factory.make(
        StorageConfiguration(
          name: _storageName,
          version: _storageVersion,
          encrypted: false,
        ),
      );

  @override
  Future<void> prefetch() async {
    _collection = await _storage.getSyncCollection();
  }

  ThemeMode get currentThemeMode => themeMode;

  ThemeMode get themeMode {
    final value = _collection?.get(kThemeModeKey);
    for (final mode in ThemeMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return ThemeMode.system;
  }

  Future<void> setThemeMode(ThemeMode mode) {
    return _storage.put(kThemeModeKey, mode.name);
  }
}
