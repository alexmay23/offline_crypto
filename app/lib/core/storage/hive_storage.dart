import 'package:app_template/core/storage/encryption.dart';
import 'package:app_template/core/storage/storage.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

class _HiveBoxWrapper<K, T> implements StorageSyncCollection<K, T> {
  final Box<T> _box;

  _HiveBoxWrapper(this._box);

  @override
  T? get(K key) => _box.get(key);

  @override
  Iterable<K> getKeys() => List<K>.from(_box.keys);

  @override
  int get count => _box.length;

  @override
  bool containsKey(K key) {
    return _box.containsKey(key);
  }
}

class HiveStorage<K, T> extends _BaseHiveStorage<K, T, Box<T>> {
  HiveStorage(super.configuration);

  @override
  Future<Box<T>> _initialize() {
    return Hive.openBox<T>(
      _configuration.name,
      path: _configuration.path,
      bytes: _configuration.inMemory ? Uint8List(0) : null,
      encryptionCipher: _configuration.cipher,
    );
  }

  final _deepEq = const DeepCollectionEquality();

  @override
  Future<T?> get(K key) async {
    await initializeIfNeed();
    return _box!.get(key);
  }

  @override
  Future<void> put(K key, T value) async {
    await initializeIfNeed();
    if (!await _checkIfTheSameInBox(key, value)) {
      await _box!.put(key, value);
    }
  }

  Future<bool> _checkIfTheSameInBox(K key, T value) async {
    if (_box!.containsKey(key)) {
      final oldValue = _box!.get(key);
      if (!_deepEq.equals(oldValue, value)) {
        return false;
      }
    } else {
      return false;
    }
    return true;
  }

  @override
  Future<void> putAll(Map<K, T> values, {bool deleteMissed = false}) async {
    await initializeIfNeed();
    final Set<K> toDeleteKeys = {};
    if (deleteMissed) {
      toDeleteKeys.addAll(
        _box!.keys.whereType<K>().toSet().difference(values.keys.toSet()),
      );
    }

    final Map<K, T> different = {};
    for (final entry in values.entries) {
      if (!await _checkIfTheSameInBox(entry.key, entry.value)) {
        different[entry.key] = entry.value;
      }
    }
    if (different.isNotEmpty) {
      await _box!.putAll(different);
    }

    if (deleteMissed && toDeleteKeys.isNotEmpty) {
      await _box!.deleteAll(toDeleteKeys);
    }
  }

  @override
  Future<Map<K, T>> find({Filter<T>? filter}) async {
    await initializeIfNeed();
    final result = Map<K, T>.from(_box!.toMap());
    result.removeWhere((key, value) => value == null);
    if (filter == null) {
      return result;
    }
    result.removeWhere((key, value) => !filter(value));
    return result;
  }

  @override
  Future<void> deleteAll(Iterable<K> keys) async {
    await initializeIfNeed();
    return _box!.deleteAll(keys);
  }

  @override
  Future<StorageSyncCollection<K, T>> getSyncCollection() async {
    await initializeIfNeed();
    return _HiveBoxWrapper(_box!);
  }

  @override
  Future<void> flush() async {
    await initializeIfNeed();
    return _box!.flush();
  }
}

typedef InitializedCallback<K, T> = Future<void> Function(Storage<K, T>);

class HiveInternalConfiguration<K, T> {
  final String name;
  final HiveCipher? cipher;
  final String? path;
  final bool inMemory;
  final int initRetryCount;
  final InitializedCallback<K, T>? initializedCallback;

  HiveInternalConfiguration({
    required this.name,
    required this.inMemory,
    this.cipher,
    this.path,
    this.initializedCallback,
    this.initRetryCount = 5,
  });
}

abstract class _BaseHiveStorage<K, T, B extends BoxBase<T>>
    implements Storage<K, T> {
  B? _box;

  final HiveInternalConfiguration<K, T> _configuration;

  _BaseHiveStorage(this._configuration);

  Future<B> _initialize();

  int _initRetryAttempt = 0;

  @override
  Future<void> initializeIfNeed() async {
    if (_box != null && _box!.isOpen) {
      return;
    }
    try {
      _box = await _initialize();
      if (_configuration.initializedCallback != null) {
        await _configuration.initializedCallback!(this);
      }
      _initRetryAttempt = 0;
    } catch (e) {
      debugPrint('Hive box ${_configuration.name} initialization failed: $e');
      if (!_configuration.inMemory) {
        await _safeClearNotOpenBox(_configuration.name);
      }
      if (++_initRetryAttempt < _configuration.initRetryCount) {
        await initializeIfNeed();
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<void> close() async {
    await _box?.close();
    _box = null;
  }

  @override
  Stream<ValueEvent<K, T>> subscribe({K? key}) async* {
    await initializeIfNeed();
    yield* _box!
        .watch(key: key)
        .map(
          (event) => ValueEvent<K, T>(
            value: event.value,
            deleted: event.deleted,
            key: event.key as K,
          ),
        );
  }

  @override
  Future<void> clear() async {
    if (_box != null) {
      try {
        await _box!.clear();
      } on HiveError {
        _box = null;
        await clear();
      }
    } else if (!_configuration.inMemory) {
      await _safeClearNotOpenBox(_configuration.name);
    }
  }
}

class HiveEncryptionManager extends BaseEncryptionManager {
  @override
  List<int> generateKey() => Hive.generateSecureKey();
}

Future<void> _safeClearNotOpenBox(String name) async {
  if (!kIsWeb) {
    try {
      return await Hive.deleteBoxFromDisk(name);
    } catch (e) {
      debugPrint('Caught an error during cleaning box $name');
    }
  }
}

class HiveStorageFactory implements StorageFactory {
  late final Box<dynamic> _box;

  final EncryptionManager _encryptionManager;

  List<int>? _encryptionKey;

  final List<String> ignoreAutomatedCleanup = [];

  final Map<String, Clearable> _cache = {};

  HiveStorageFactory({required EncryptionManager encryptionManager})
    : _encryptionManager = encryptionManager;

  @override
  Future<void> init({
    String? subDirectory,
    bool encryptFactoryBox = !kIsWeb,
    String factoryBoxName = '__factory',
  }) async {
    await Hive.initFlutter(subDirectory);
    _encryptionKey = kIsWeb ? null : await _encryptionManager.getKey();
    _box = await Hive.openBox<dynamic>(
      factoryBoxName,
      encryptionCipher:
          encryptFactoryBox && _encryptionKey != null
              ? HiveAesCipher(_encryptionKey!)
              : null,
    );
  }

  @override
  Storage<K, T> make<K, T>(StorageConfiguration configuration) {
    final config = HiveInternalConfiguration<K, T>(
      name: configuration.name,
      cipher:
          configuration.encrypted && _encryptionKey != null
              ? HiveAesCipher(_encryptionKey!)
              : null,
      inMemory: configuration.inMemory,
      initializedCallback: (storage) async {
        // There is no sense doing this in memory.
        if (configuration.inMemory) {
          // Ensure that we have a clean key.
          await _box.delete(configuration.name);
        } else {
          if (configuration.version != null) {
            final lastVersion = _box.get(configuration.name);
            if (lastVersion != null && lastVersion != configuration.version) {
              await storage.clear();
            }
            await _box.put(configuration.name, configuration.version);
          }
        }
      },
    );
    final storage = HiveStorage<K, T>(config);
    if (configuration.automatedCleanup) {
      _cache[configuration.name] = storage;
    } else {
      ignoreAutomatedCleanup.add(configuration.name);
    }
    return storage;
  }

  @override
  Future<void> cleanup() async {
    final keys = _box.keys.toList();
    final futures = <Future<void>>[];
    for (final key in _cache.keys) {
      futures.add(_cache[key]!.clear());
      keys.remove(key);
    }
    for (final key in keys) {
      if (!ignoreAutomatedCleanup.contains(key)) {
        futures.add(_safeClearNotOpenBox(key));
      }
    }
    await Future.wait(futures);
  }
}
