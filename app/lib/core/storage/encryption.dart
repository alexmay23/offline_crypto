import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class EncryptionManager {
  Future<List<int>> getKey();

  Future<bool> keyExists();
}

abstract class BaseEncryptionManager implements EncryptionManager {
  Uint8List? _key;

  /// Replace the prefix with your app's bundle/package id.
  static const String kEncryptionKey = 'com.example.app_template.encryption';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  Future<List<int>> getKey() async {
    if (_key != null) {
      return _key!;
    }
    var storageKey = await _storage.read(key: kEncryptionKey);
    if (storageKey == null) {
      final newKey = generateKey();
      await _storage.write(key: kEncryptionKey, value: base64Encode(newKey));
      storageKey = await _storage.read(key: kEncryptionKey);
    }
    _key = base64Decode(storageKey!);
    return _key!;
  }

  List<int> generateKey();

  @override
  Future<bool> keyExists() async {
    return (await _storage.read(key: kEncryptionKey) != null);
  }
}
