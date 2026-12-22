library;

import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

const int offlineAbiVersion = 1;

const int offlineOk = 0;
const int offlineErrInvalidArgument = 1;
const int offlineErrCellOverflow = 2;
const int offlineErrTooManyRefs = 3;
const int offlineErrInvalidBitLength = 4;
const int offlineErrIntegerOverflow = 5;
const int offlineErrSliceUnderflow = 6;
const int offlineErrTrailingData = 7;
const int offlineErrInvalidCoins = 8;
const int offlineErrInvalidAddress = 9;
const int offlineErrInvalidCell = 10;
const int offlineErrInvalidBoc = 11;
const int offlineErrCrcMismatch = 12;
const int offlineErrInvalidKey = 13;
const int offlineErrInvalidSignature = 14;
const int offlineErrInvalidChain = 15;
const int offlineErrNoteAddressMismatch = 16;
const int offlineErrChainTooLong = 17;
const int offlineErrHolderMismatch = 18;
const int offlineErrInvalidMessage = 19;

String offlineStatusName(int code) {
  return switch (code) {
    offlineOk => 'ok',
    offlineErrInvalidArgument => 'invalid argument',
    offlineErrCellOverflow => 'cell overflow',
    offlineErrTooManyRefs => 'too many refs',
    offlineErrInvalidBitLength => 'invalid bit length',
    offlineErrIntegerOverflow => 'integer overflow',
    offlineErrSliceUnderflow => 'slice underflow',
    offlineErrTrailingData => 'trailing data',
    offlineErrInvalidCoins => 'invalid coins',
    offlineErrInvalidAddress => 'invalid address',
    offlineErrInvalidCell => 'invalid cell',
    offlineErrInvalidBoc => 'invalid boc',
    offlineErrCrcMismatch => 'crc mismatch',
    offlineErrInvalidKey => 'invalid key',
    offlineErrInvalidSignature => 'invalid signature',
    offlineErrInvalidChain => 'invalid chain',
    offlineErrNoteAddressMismatch => 'note address mismatch',
    offlineErrChainTooLong => 'chain too long',
    offlineErrHolderMismatch => 'holder mismatch',
    offlineErrInvalidMessage => 'invalid message',
    _ => 'unknown status $code',
  };
}

class OfflineCoreException implements Exception {
  final int code;
  final String operation;

  const OfflineCoreException(this.code, this.operation);

  String get statusName => offlineStatusName(code);

  @override
  String toString() => 'OfflineCoreException($operation): $statusName ($code)';
}

class VerifiedNoteChain {
  final Uint8List holderPublicKey;
  final int links;

  const VerifiedNoteChain({required this.holderPublicKey, required this.links});
}

final class OfflineBuffer extends ffi.Struct {
  external ffi.Pointer<ffi.Uint8> data;

  @ffi.Size()
  external int len;
}

typedef _AbiVersionNative = ffi.Uint32 Function();
typedef _AbiVersionDart = int Function();

typedef _BufferFreeNative = ffi.Void Function(ffi.Pointer<OfflineBuffer>);
typedef _BufferFreeDart = void Function(ffi.Pointer<OfflineBuffer>);

typedef _Base64UrlEncodeNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _Base64UrlEncodeDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<OfflineBuffer>,
    );

typedef _AddressParseNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Int8>,
      ffi.Pointer<ffi.Uint8>,
    );
typedef _AddressParseDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Int8>,
      ffi.Pointer<ffi.Uint8>,
    );

typedef _CellHashNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
    );
typedef _CellHashDart =
    int Function(ffi.Pointer<ffi.Uint8>, int, ffi.Pointer<ffi.Uint8>);

typedef _Ed25519PublicKeyNative =
    ffi.Int32 Function(ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _Ed25519PublicKeyDart =
    int Function(ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);

typedef _Ed25519SignNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
    );
typedef _Ed25519SignDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
    );

typedef _Ed25519VerifyNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
    );
typedef _Ed25519VerifyDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
    );

typedef _BuildInitialNoteNative =
    ffi.Int32 Function(
      ffi.Int8,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _BuildInitialNoteDart =
    int Function(int, ffi.Pointer<ffi.Uint8>, ffi.Pointer<OfflineBuffer>);

typedef _ParseInitialNoteNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Int8>,
      ffi.Pointer<ffi.Uint8>,
    );
typedef _ParseInitialNoteDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Int8>,
      ffi.Pointer<ffi.Uint8>,
    );

typedef _BuildRootSignedNoteNative =
    ffi.Int32 Function(
      ffi.Int8,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _BuildRootSignedNoteDart =
    int Function(
      int,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );

typedef _BuildSignedNoteNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _BuildSignedNoteDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );

typedef _AppendSignedNoteNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _AppendSignedNoteDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<OfflineBuffer>,
    );

typedef _CalcSignedNoteHashNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
    );
typedef _CalcSignedNoteHashDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
    );

typedef _VerifyNoteChainNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Int8,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Size>,
    );
typedef _VerifyNoteChainDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      int,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      ffi.Pointer<ffi.Size>,
    );

typedef _EphemeralCertificateMessageNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _EphemeralCertificateMessageDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<OfflineBuffer>,
    );

typedef _LoginProofMessageNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Int64,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _LoginProofMessageDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<OfflineBuffer>,
    );

typedef _RequestSignatureMessageNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Int64,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
      ffi.Pointer<OfflineBuffer>,
    );
typedef _RequestSignatureMessageDart =
    int Function(
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<ffi.Uint8>,
      int,
      ffi.Pointer<OfflineBuffer>,
    );

class _OfflineBindings {
  final ffi.DynamicLibrary _library;

  _OfflineBindings(this._library);

  late final abiVersion =
      _library.lookupFunction<_AbiVersionNative, _AbiVersionDart>(
        'offline_abi_version',
      );

  late final bufferFree = _library
      .lookupFunction<_BufferFreeNative, _BufferFreeDart>(
        'offline_buffer_free',
      );

  late final base64UrlEncode = _library
      .lookupFunction<_Base64UrlEncodeNative, _Base64UrlEncodeDart>(
        'offline_base64url_encode',
      );

  late final addressParse = _library
      .lookupFunction<_AddressParseNative, _AddressParseDart>(
        'offline_address_parse',
      );

  late final cellHash = _library
      .lookupFunction<_CellHashNative, _CellHashDart>(
        'offline_cell_hash',
      );

  late final ed25519PublicKey = _library
      .lookupFunction<_Ed25519PublicKeyNative, _Ed25519PublicKeyDart>(
        'offline_ed25519_public_key',
      );

  late final ed25519Sign = _library
      .lookupFunction<_Ed25519SignNative, _Ed25519SignDart>(
        'offline_ed25519_sign',
      );

  late final ed25519Verify = _library
      .lookupFunction<_Ed25519VerifyNative, _Ed25519VerifyDart>(
        'offline_ed25519_verify',
      );

  late final buildInitialNote = _library
      .lookupFunction<_BuildInitialNoteNative, _BuildInitialNoteDart>(
        'offline_build_initial_note',
      );

  late final parseInitialNote = _library
      .lookupFunction<_ParseInitialNoteNative, _ParseInitialNoteDart>(
        'offline_parse_initial_note',
      );

  late final buildRootSignedNote = _library
      .lookupFunction<_BuildRootSignedNoteNative, _BuildRootSignedNoteDart>(
        'offline_build_root_signed_note',
      );

  late final buildSignedNote = _library
      .lookupFunction<_BuildSignedNoteNative, _BuildSignedNoteDart>(
        'offline_build_signed_note',
      );

  late final appendSignedNote = _library
      .lookupFunction<_AppendSignedNoteNative, _AppendSignedNoteDart>(
        'offline_append_signed_note',
      );

  late final calcSignedNoteHash = _library
      .lookupFunction<_CalcSignedNoteHashNative, _CalcSignedNoteHashDart>(
        'offline_calc_signed_note_hash',
      );

  late final verifyNoteChain = _library
      .lookupFunction<_VerifyNoteChainNative, _VerifyNoteChainDart>(
        'offline_verify_note_chain',
      );

  late final ephemeralCertificateMessage = _library.lookupFunction<
    _EphemeralCertificateMessageNative,
    _EphemeralCertificateMessageDart
  >('offline_ephemeral_certificate_message');

  late final loginProofMessage = _library
      .lookupFunction<_LoginProofMessageNative, _LoginProofMessageDart>(
        'offline_login_proof_message',
      );

  late final requestSignatureMessage = _library.lookupFunction<
    _RequestSignatureMessageNative,
    _RequestSignatureMessageDart
  >('offline_request_signature_message');
}

ffi.DynamicLibrary _openDefaultLibrary() {
  final override = Platform.environment['OFFLINE_CORE_LIB'];
  if (override != null && override.isNotEmpty) {
    return ffi.DynamicLibrary.open(override);
  }
  if (Platform.isMacOS || Platform.isIOS) {
    try {
      return ffi.DynamicLibrary.open(
        'offline_core_ffi.framework/offline_core_ffi',
      );
    } catch (_) {
      // Fall through to symbols linked into the running process.
    }
    final process = ffi.DynamicLibrary.process();
    try {
      process.lookup<ffi.NativeFunction<ffi.Uint32 Function()>>(
        'offline_abi_version',
      );
      return process;
    } catch (_) {
      throw StateError(
        'Unable to load the offline core native library. '
        'Run scripts/build_native.sh to build the Rust libraries.',
      );
    }
  }
  if (Platform.isAndroid || Platform.isLinux) {
    return ffi.DynamicLibrary.open('liboffline_ffi.so');
  }
  if (Platform.isWindows) {
    return ffi.DynamicLibrary.open('offline_ffi.dll');
  }
  throw UnsupportedError(
    'Unsupported platform for offline_core_ffi: ${Platform.operatingSystem}',
  );
}

class _NativeBytes {
  final ffi.Pointer<ffi.Uint8> ptr;
  final int length;

  _NativeBytes._(this.ptr, this.length);

  factory _NativeBytes.alloc(List<int> bytes) {
    if (bytes.isEmpty) {
      return _NativeBytes._(ffi.nullptr, 0);
    }
    final ptr = calloc<ffi.Uint8>(bytes.length);
    ptr.asTypedList(bytes.length).setAll(0, bytes);
    return _NativeBytes._(ptr, bytes.length);
  }

  void free() {
    if (ptr != ffi.nullptr) {
      calloc.free(ptr);
    }
  }
}

void _checkStatus(int status, String operation) {
  if (status != offlineOk) {
    throw OfflineCoreException(status, operation);
  }
}

void _requireLength(Uint8List value, int expected, String name) {
  if (value.length != expected) {
    throw ArgumentError.value(
      value.length,
      name,
      'must be $expected bytes',
    );
  }
}

void _requireWorkchainRange(int workchain, String name) {
  if (workchain < -128 || workchain > 127) {
    throw ArgumentError.value(workchain, name, 'must fit in int8');
  }
}

/// Safe wrapper around the shared Rust `offline-ffi` C ABI.
class OfflineCore {
  final _OfflineBindings _bindings;

  OfflineCore._(this._bindings);

  /// Loads the native library using platform defaults.
  factory OfflineCore.load({ffi.DynamicLibrary? library}) {
    return OfflineCore.fromLibrary(library ?? _openDefaultLibrary());
  }

  /// Creates a binding against an explicitly opened library (used by tests).
  factory OfflineCore.fromLibrary(ffi.DynamicLibrary library) {
    final core = OfflineCore._(_OfflineBindings(library));
    final abi = core.abiVersion;
    if (abi != offlineAbiVersion) {
      throw StateError(
        'Unsupported offline core ABI version $abi '
        '(expected $offlineAbiVersion)',
      );
    }
    return core;
  }

  int get abiVersion => _bindings.abiVersion();

  Uint8List _callOutBuffer(
    String operation,
    int Function(ffi.Pointer<OfflineBuffer> out) invoke,
  ) {
    final out = calloc<OfflineBuffer>();
    try {
      _checkStatus(invoke(out), operation);
      final data = out.ref.data;
      final len = out.ref.len;
      if (data == ffi.nullptr || len == 0) {
        return Uint8List(0);
      }
      return Uint8List.fromList(data.asTypedList(len));
    } finally {
      _bindings.bufferFree(out);
      calloc.free(out);
    }
  }

  Uint8List _callFixedOut(
    String operation,
    int size,
    int Function(ffi.Pointer<ffi.Uint8> out) invoke,
  ) {
    final out = calloc<ffi.Uint8>(size);
    try {
      _checkStatus(invoke(out), operation);
      return Uint8List.fromList(out.asTypedList(size));
    } finally {
      calloc.free(out);
    }
  }

  Uint8List base64UrlEncode(Uint8List data) {
    final input = _NativeBytes.alloc(data);
    try {
      return _callOutBuffer(
        'base64url_encode',
        (out) => _bindings.base64UrlEncode(input.ptr, input.length, out),
      );
    } finally {
      input.free();
    }
  }

  ({int workchain, Uint8List hash}) parseAddress(String text) {
    final input = _NativeBytes.alloc(utf8.encode(text));
    final workchain = calloc<ffi.Int8>();
    final hash = calloc<ffi.Uint8>(32);
    try {
      _checkStatus(
        _bindings.addressParse(input.ptr, input.length, workchain, hash),
        'address_parse',
      );
      return (
        workchain: workchain.value,
        hash: Uint8List.fromList(hash.asTypedList(32)),
      );
    } finally {
      input.free();
      calloc.free(workchain);
      calloc.free(hash);
    }
  }

  Uint8List cellHash(Uint8List boc) {
    final input = _NativeBytes.alloc(boc);
    try {
      return _callFixedOut(
        'cell_hash',
        32,
        (out) => _bindings.cellHash(input.ptr, input.length, out),
      );
    } finally {
      input.free();
    }
  }

  Uint8List ed25519PublicKey(Uint8List seed) {
    _requireLength(seed, 32, 'seed');
    final input = _NativeBytes.alloc(seed);
    try {
      return _callFixedOut(
        'ed25519_public_key',
        32,
        (out) => _bindings.ed25519PublicKey(input.ptr, out),
      );
    } finally {
      input.free();
    }
  }

  Uint8List ed25519Sign(Uint8List seed, List<int> message) {
    _requireLength(seed, 32, 'seed');
    final seedBytes = _NativeBytes.alloc(seed);
    final messageBytes = _NativeBytes.alloc(message);
    try {
      return _callFixedOut(
        'ed25519_sign',
        64,
        (out) => _bindings.ed25519Sign(
          seedBytes.ptr,
          messageBytes.ptr,
          messageBytes.length,
          out,
        ),
      );
    } finally {
      seedBytes.free();
      messageBytes.free();
    }
  }

  bool ed25519Verify(
    Uint8List publicKey,
    List<int> message,
    Uint8List signature,
  ) {
    _requireLength(publicKey, 32, 'publicKey');
    _requireLength(signature, 64, 'signature');
    final publicKeyBytes = _NativeBytes.alloc(publicKey);
    final messageBytes = _NativeBytes.alloc(message);
    final signatureBytes = _NativeBytes.alloc(signature);
    try {
      final status = _bindings.ed25519Verify(
        publicKeyBytes.ptr,
        messageBytes.ptr,
        messageBytes.length,
        signatureBytes.ptr,
      );
      if (status == offlineOk) {
        return true;
      }
      if (status == offlineErrInvalidSignature) {
        return false;
      }
      throw OfflineCoreException(status, 'ed25519_verify');
    } finally {
      publicKeyBytes.free();
      messageBytes.free();
      signatureBytes.free();
    }
  }

  Uint8List buildInitialNote(int workchain, Uint8List noteHash) {
    _requireLength(noteHash, 32, 'noteHash');
    _requireWorkchainRange(workchain, 'workchain');
    final hashBytes = _NativeBytes.alloc(noteHash);
    try {
      return _callOutBuffer(
        'build_initial_note',
        (out) => _bindings.buildInitialNote(workchain, hashBytes.ptr, out),
      );
    } finally {
      hashBytes.free();
    }
  }

  ({int workchain, Uint8List hash}) parseInitialNote(Uint8List boc) {
    final input = _NativeBytes.alloc(boc);
    final workchain = calloc<ffi.Int8>();
    final hash = calloc<ffi.Uint8>(32);
    try {
      _checkStatus(
        _bindings.parseInitialNote(input.ptr, input.length, workchain, hash),
        'parse_initial_note',
      );
      return (
        workchain: workchain.value,
        hash: Uint8List.fromList(hash.asTypedList(32)),
      );
    } finally {
      input.free();
      calloc.free(workchain);
      calloc.free(hash);
    }
  }

  Uint8List buildRootSignedNote({
    required int noteWorkchain,
    required Uint8List noteHash,
    required Uint8List holderPublicKey,
    required Uint8List authoritySeed,
  }) {
    _requireWorkchainRange(noteWorkchain, 'noteWorkchain');
    _requireLength(noteHash, 32, 'noteHash');
    _requireLength(holderPublicKey, 32, 'holderPublicKey');
    _requireLength(authoritySeed, 32, 'authoritySeed');
    final hashBytes = _NativeBytes.alloc(noteHash);
    final holderBytes = _NativeBytes.alloc(holderPublicKey);
    final seedBytes = _NativeBytes.alloc(authoritySeed);
    try {
      return _callOutBuffer(
        'build_root_signed_note',
        (out) => _bindings.buildRootSignedNote(
          noteWorkchain,
          hashBytes.ptr,
          holderBytes.ptr,
          seedBytes.ptr,
          out,
        ),
      );
    } finally {
      hashBytes.free();
      holderBytes.free();
      seedBytes.free();
    }
  }

  Uint8List buildSignedNote({
    required Uint8List dataBoc,
    required Uint8List recipientPublicKey,
    required Uint8List signerSeed,
  }) {
    _requireLength(recipientPublicKey, 32, 'recipientPublicKey');
    _requireLength(signerSeed, 32, 'signerSeed');
    final dataBytes = _NativeBytes.alloc(dataBoc);
    final recipientBytes = _NativeBytes.alloc(recipientPublicKey);
    final seedBytes = _NativeBytes.alloc(signerSeed);
    try {
      return _callOutBuffer(
        'build_signed_note',
        (out) => _bindings.buildSignedNote(
          dataBytes.ptr,
          dataBytes.length,
          recipientBytes.ptr,
          seedBytes.ptr,
          out,
        ),
      );
    } finally {
      dataBytes.free();
      recipientBytes.free();
      seedBytes.free();
    }
  }

  Uint8List appendSignedNote({
    required Uint8List previousBoc,
    required Uint8List newHolderPublicKey,
    required Uint8List currentHolderSeed,
  }) {
    _requireLength(newHolderPublicKey, 32, 'newHolderPublicKey');
    _requireLength(currentHolderSeed, 32, 'currentHolderSeed');
    final previousBytes = _NativeBytes.alloc(previousBoc);
    final holderBytes = _NativeBytes.alloc(newHolderPublicKey);
    final seedBytes = _NativeBytes.alloc(currentHolderSeed);
    try {
      return _callOutBuffer(
        'append_signed_note',
        (out) => _bindings.appendSignedNote(
          previousBytes.ptr,
          previousBytes.length,
          holderBytes.ptr,
          seedBytes.ptr,
          out,
        ),
      );
    } finally {
      previousBytes.free();
      holderBytes.free();
      seedBytes.free();
    }
  }

  Uint8List calcSignedNoteHash({
    required Uint8List dataBoc,
    required Uint8List recipientPublicKey,
  }) {
    _requireLength(recipientPublicKey, 32, 'recipientPublicKey');
    final dataBytes = _NativeBytes.alloc(dataBoc);
    final recipientBytes = _NativeBytes.alloc(recipientPublicKey);
    try {
      return _callFixedOut(
        'calc_signed_note_hash',
        32,
        (out) => _bindings.calcSignedNoteHash(
          dataBytes.ptr,
          dataBytes.length,
          recipientBytes.ptr,
          out,
        ),
      );
    } finally {
      dataBytes.free();
      recipientBytes.free();
    }
  }

  VerifiedNoteChain verifyNoteChain({
    required Uint8List chainBoc,
    required int noteWorkchain,
    required Uint8List noteHash,
    required Uint8List issuerPublicKey,
    int maxLinks = 10,
  }) {
    _requireWorkchainRange(noteWorkchain, 'noteWorkchain');
    _requireLength(noteHash, 32, 'noteHash');
    _requireLength(issuerPublicKey, 32, 'issuerPublicKey');
    if (maxLinks < 0) {
      throw ArgumentError.value(maxLinks, 'maxLinks', 'must not be negative');
    }
    final chainBytes = _NativeBytes.alloc(chainBoc);
    final hashBytes = _NativeBytes.alloc(noteHash);
    final issuerBytes = _NativeBytes.alloc(issuerPublicKey);
    final holderOut = calloc<ffi.Uint8>(32);
    final linksOut = calloc<ffi.Size>();
    try {
      _checkStatus(
        _bindings.verifyNoteChain(
          chainBytes.ptr,
          chainBytes.length,
          noteWorkchain,
          hashBytes.ptr,
          issuerBytes.ptr,
          maxLinks,
          holderOut,
          linksOut,
        ),
        'verify_note_chain',
      );
      return VerifiedNoteChain(
        holderPublicKey: Uint8List.fromList(holderOut.asTypedList(32)),
        links: linksOut.value,
      );
    } finally {
      chainBytes.free();
      hashBytes.free();
      issuerBytes.free();
      calloc.free(holderOut);
      calloc.free(linksOut);
    }
  }

  Uint8List ephemeralCertificateMessage({
    required Uint8List masterPublicKey,
    required Uint8List ephemeralPublicKey,
  }) {
    final master = _NativeBytes.alloc(masterPublicKey);
    final ephemeral = _NativeBytes.alloc(ephemeralPublicKey);
    try {
      return _callOutBuffer(
        'ephemeral_certificate_message',
        (out) => _bindings.ephemeralCertificateMessage(
          master.ptr,
          master.length,
          ephemeral.ptr,
          ephemeral.length,
          out,
        ),
      );
    } finally {
      master.free();
      ephemeral.free();
    }
  }

  Uint8List loginProofMessage({
    required Uint8List masterPublicKey,
    required Uint8List ephemeralPublicKey,
    required int timestamp,
    required Uint8List nonce,
  }) {
    final master = _NativeBytes.alloc(masterPublicKey);
    final ephemeral = _NativeBytes.alloc(ephemeralPublicKey);
    final nonceBytes = _NativeBytes.alloc(nonce);
    try {
      return _callOutBuffer(
        'login_proof_message',
        (out) => _bindings.loginProofMessage(
          master.ptr,
          master.length,
          ephemeral.ptr,
          ephemeral.length,
          timestamp,
          nonceBytes.ptr,
          nonceBytes.length,
          out,
        ),
      );
    } finally {
      master.free();
      ephemeral.free();
      nonceBytes.free();
    }
  }

  Uint8List requestSignatureMessage({
    required String method,
    required String path,
    required String rawQuery,
    required Uint8List rawBody,
    required int timestamp,
    required String nonceBase64Url,
    required String sessionId,
  }) {
    final methodBytes = _NativeBytes.alloc(utf8.encode(method));
    final pathBytes = _NativeBytes.alloc(utf8.encode(path));
    final queryBytes = _NativeBytes.alloc(utf8.encode(rawQuery));
    final bodyBytes = _NativeBytes.alloc(rawBody);
    final nonceBytes = _NativeBytes.alloc(utf8.encode(nonceBase64Url));
    final sessionBytes = _NativeBytes.alloc(utf8.encode(sessionId));
    try {
      return _callOutBuffer(
        'request_signature_message',
        (out) => _bindings.requestSignatureMessage(
          methodBytes.ptr,
          methodBytes.length,
          pathBytes.ptr,
          pathBytes.length,
          queryBytes.ptr,
          queryBytes.length,
          bodyBytes.ptr,
          bodyBytes.length,
          timestamp,
          nonceBytes.ptr,
          nonceBytes.length,
          sessionBytes.ptr,
          sessionBytes.length,
          out,
        ),
      );
    } finally {
      methodBytes.free();
      pathBytes.free();
      queryBytes.free();
      bodyBytes.free();
      nonceBytes.free();
      sessionBytes.free();
    }
  }
}
