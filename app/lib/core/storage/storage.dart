import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';

class ValueEvent<K, T> {
  final T? value;
  final bool deleted;
  final K key;

  ValueEvent({required this.value, required this.deleted, required this.key});
}

typedef Filter<T> = bool Function(T);

abstract class Clearable {
  Future<void> clear();
}

abstract class StorageSyncCollection<K, T> {
  T? get(K key);

  int get count;

  bool containsKey(K key);

  Iterable<K> getKeys();
}

extension ToMapExtension<K, T> on StorageSyncCollection<K, T> {
  Map<K, T> toMap() => {for (var key in getKeys()) key: get(key) as T};
}

typedef Mapper<T, P> = P? Function(T);

class ProxyWrapper<K, T, P> implements StorageSyncCollection<K, P> {
  final StorageSyncCollection<K, T> _collection;
  final Mapper<T, P> _mapper;

  ProxyWrapper(this._collection, this._mapper);

  @override
  bool containsKey(K key) {
    return _collection.containsKey(key);
  }

  @override
  int get count => _collection.count;

  @override
  P? get(K key) {
    final item = _collection.get(key);
    if (item == null) {
      return null;
    }
    return _mapper(item);
  }

  @override
  Iterable<K> getKeys() => _collection.getKeys();
}

class MapWrapper<K, T> implements StorageSyncCollection<K, T> {
  final Map<K, T> _map;

  MapWrapper(this._map);

  @override
  T? get(K key) => _map[key];

  @override
  Iterable<K> getKeys() => _map.keys;

  @override
  int get count => _map.length;

  @override
  bool containsKey(K key) {
    return _map.containsKey(key);
  }
}

abstract class StorageRead<K, T> {
  Future<T?> get(K key);

  Future<Map<K, T>> find({Filter<T>? filter});
}

abstract class StorageWrite<K, T> {
  Future<void> put(K key, T value);

  Future<void> putAll(Map<K, T> values, {bool deleteMissed = false});

  Future<void> deleteAll(Iterable<K> keys);
}

abstract class Storage<K, T>
    implements StorageRead<K, T>, StorageWrite<K, T>, Clearable {
  Future<void> close();

  Future<void> initializeIfNeed();

  Future<StorageSyncCollection<K, T>> getSyncCollection();

  Stream<ValueEvent<K, T>> subscribe({K? key});

  Future<void> flush();
}

class StorageConfiguration {
  final String name;
  final bool inMemory;
  final bool encrypted;
  final bool automatedCleanup;
  final String? version;

  StorageConfiguration({
    required this.name,
    this.encrypted = !kIsWeb,
    this.automatedCleanup = true,
    this.inMemory = kIsWeb,
    this.version,
  });
}

abstract class StorageFactory {
  Future<void> init();

  Storage<K, T> make<K, T>(StorageConfiguration configuration);

  Future<void> cleanup();
}

extension StorageExtensions<K, T> on Storage<K, T> {
  Stream<Map<K, T>> subscribeAll({
    Filter<T>? filter,
    required Duration debounceDuration,
  }) async* {
    yield await find(filter: filter);
    await for (final _ in subscribe().debounceTime(debounceDuration)) {
      yield await find(filter: filter);
    }
  }
}
