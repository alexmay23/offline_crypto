import 'package:app_template/core/network/network.dart';

class AppError {
  final int code;
  final String? description;
  final int? timestamp;

  AppError({required this.code, required this.description, this.timestamp});

  AppError copyWith({int? code, String? description, int? timestamp}) {
    return AppError(
      code: code ?? this.code,
      description: description ?? this.description,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppError &&
          runtimeType == other.runtimeType &&
          code == other.code &&
          description == other.description &&
          timestamp == other.timestamp;

  @override
  int get hashCode => code.hashCode ^ description.hashCode ^ timestamp.hashCode;

  static AppError fromApiException(APIException exception) {
    return AppError(
      code: exception.errorCode,
      description: exception.verbose,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class ObjectState {
  final bool loading;
  final AppError? error;

  static const kLoading = 'loading';
  static const kErrorCode = 'error_code';
  static const kErrorDescription = 'error_description';
  static const kErrorTimestamp = 'error_timestamp';

  const ObjectState({this.loading = false, this.error});

  Map<String, dynamic> toMap() {
    return {
      kLoading: loading,
      kErrorCode: error?.code,
      kErrorDescription: error?.description,
      kErrorTimestamp: error?.timestamp,
    };
  }

  static ObjectState? decode(dynamic value) {
    if (value == null) return null;
    return ObjectState.fromMap(value);
  }

  factory ObjectState.fromMap(Map map) {
    if (map.isEmpty) return const ObjectState();
    AppError? error;
    if (map[kErrorCode] != null) {
      error = AppError(
        code: map[kErrorCode] as int,
        description: map[kErrorDescription] as String?,
        timestamp: map[kErrorTimestamp] as int?,
      );
    }
    return ObjectState(loading: map[kLoading] as bool? ?? false, error: error);
  }

  @override
  String toString() {
    return 'ObjectState{loading: $loading, error: $error}';
  }

  ObjectState copyWith({bool? loading, AppError? error}) {
    return ObjectState(
      loading: loading ?? this.loading,
      error: error ?? this.error,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ObjectState &&
          runtimeType == other.runtimeType &&
          loading == other.loading &&
          error == other.error;

  @override
  int get hashCode => loading.hashCode ^ error.hashCode;
}

class Snapshot<T> {
  final T? object;
  final ObjectState state;

  Snapshot({this.state = const ObjectState(), this.object});

  bool get initialLoading => object == null && state.loading;

  AppError? get initialError => object == null ? state.error : null;

  Snapshot<T> copyWith({T? object, ObjectState? state}) {
    return Snapshot(object: object ?? this.object, state: state ?? this.state);
  }

  Snapshot<U> map<U>(U Function(T) map) =>
      Snapshot(state: state, object: object == null ? null : map(object as T));

  @override
  String toString() {
    return 'Snapshot{object: $object, state: $state}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Snapshot &&
          runtimeType == other.runtimeType &&
          object == other.object &&
          state == other.state;

  @override
  int get hashCode => object.hashCode ^ state.hashCode;
}
