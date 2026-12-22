import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_template/core/encoding/map_coding.dart';
import 'package:app_template/core/network/auth_client.dart';
import 'package:app_template/core/network/request_signer.dart';
import 'package:http/http.dart' as http;

class BaseURLHolder {
  final String baseUrl;

  const BaseURLHolder(this.baseUrl);
}

class UnauthorizedException implements Exception {
  @override
  String toString() => 'UnauthorizedException';
}

class APIError {
  final String code;
  final String? description;
  final String? key;
  final List<String>? args;

  String get verbose {
    if (description != null && description!.isNotEmpty) {
      return description!;
    }
    var error = code;
    if (args != null) {
      error += ' ';
      error += args!.join(';');
    }
    return error;
  }

  APIError({required this.code, this.description, this.key, this.args});

  static const coder = _ApiErrorCoder._();
}

class _ApiErrorCoder implements MapCoder<APIError> {
  static const kCode = 'code';
  static const kDescription = 'description';
  static const kKey = 'key';
  static const kArgs = 'args';

  const _ApiErrorCoder._();

  @override
  APIError fromMap(Map<String, dynamic> map) {
    return APIError(
      code: map[kCode] as String,
      description: map[kDescription] as String?,
      key: map[kKey] as String?,
      args: map[kArgs] == null ? null : List<String>.from(map[kArgs]),
    );
  }

  @override
  Map<String, dynamic> toMap(APIError value) {
    return {
      kCode: value.code,
      kDescription: value.description,
      kKey: value.key,
      kArgs: value.args,
    };
  }
}

class APIException implements Exception {
  static const int formatExceptionCode = 0;
  static const int ioExceptionCode = 1;
  static const int httpException = 2;
  static const int timeoutException = 3;

  final int errorCode;
  final dynamic body;
  final Exception? underlyingException;
  final List<APIError>? errors;
  final http.Request request;

  APIException({
    required this.errorCode,
    this.body,
    required this.request,
    this.underlyingException,
  }) : errors = getErrors(body);

  @override
  String toString() => verbose;

  String get verbose {
    if (body == null) {
      if (errorCode == ioExceptionCode || errorCode == httpException) {
        return 'Network connection problem. Please check your connection and try again.';
      }
      if (errorCode == timeoutException) {
        return 'The request timed out. Please try again.';
      }
      return 'Unknown error. Code $errorCode';
    }

    if (errorCode == formatExceptionCode) {
      return 'Unexpected response format. Please try again later.';
    }
    if (errors == null || errors!.isEmpty) {
      return 'Unexpected error response.';
    }
    return errors!.map((error) => error.verbose).join('; ');
  }

  static List<APIError>? getErrors(dynamic body) {
    if (body == null || body is String) {
      return null;
    }
    final errors = body['errors'];
    if (errors == null) return null;
    return List.from(errors)
        .map((e) => Map<String, dynamic>.from(e))
        .map(APIError.coder.fromMap)
        .toList();
  }
}

typedef HeaderBuilder = Map<String, String> Function();

class HttpRequestFactory {
  final BaseURLHolder _baseURLHolder;
  final RequestSigner _requestSigner;
  final HeaderBuilder? _additionalHeadersBuilder;

  HttpRequestFactory({
    required BaseURLHolder baseURLHolder,
    required RequestSigner requestSigner,
    HeaderBuilder? additionalHeadersBuilder,
  }) : _baseURLHolder = baseURLHolder,
       _requestSigner = requestSigner,
       _additionalHeadersBuilder = additionalHeadersBuilder;

  Future<http.Request> assembleRequest({
    required String method,
    required String path,
    bool signRequest = true,
    Map<String, String>? queryParams,
    Map<String, String>? additionalHeaders,
    dynamic body,
  }) async {
    final base = Uri.parse(_baseURLHolder.baseUrl);
    final basePath =
        base.path.endsWith('/')
            ? base.path.substring(0, base.path.length - 1)
            : base.path;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final request = http.Request(
      method,
      base.replace(
        path: '$basePath$normalizedPath',
        queryParameters: queryParams,
      ),
    );

    if (additionalHeaders != null) {
      request.headers.addAll(additionalHeaders);
    }
    if (_additionalHeadersBuilder != null) {
      request.headers.addAll(_additionalHeadersBuilder());
    }

    if (body != null) {
      request.encoding = utf8;
      request.headers.addAll({'Content-Type': 'application/json'});
      request.body = jsonEncode(body);
    }

    if (signRequest) {
      return _requestSigner.signRequest(request);
    }
    return request;
  }
}

class HttpRequestPerformer {
  final Duration timeout;

  const HttpRequestPerformer({this.timeout = const Duration(seconds: 50)});

  Future<dynamic> performRequest(http.Request request) async {
    final client = http.Client();
    String? stringBody;
    try {
      final streamedResponse = await client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamedResponse);
      stringBody = utf8.decode(response.bodyBytes);
      final body = jsonDecode(stringBody);

      if (response.statusCode >= 400) {
        throw APIException(
          request: request,
          errorCode: response.statusCode,
          body: body,
        );
      }
      return body;
    } on http.ClientException catch (e) {
      throw APIException(
        request: request,
        underlyingException: e,
        errorCode: APIException.httpException,
      );
    } on TimeoutException catch (e) {
      throw APIException(
        request: request,
        underlyingException: e,
        errorCode: APIException.timeoutException,
      );
    } on FormatException catch (e) {
      throw APIException(
        request: request,
        body: stringBody,
        underlyingException: e,
        errorCode: APIException.formatExceptionCode,
      );
    } on IOException catch (e) {
      throw APIException(
        request: request,
        errorCode: APIException.ioExceptionCode,
        underlyingException: e,
      );
    } finally {
      client.close();
    }
  }
}

class BaseAPI {
  final HttpRequestFactory requestFactory;
  final HttpRequestPerformer requestPerformer;

  const BaseAPI({required this.requestFactory, required this.requestPerformer});

  Future<dynamic> get(
    String path, {
    Map<String, String>? query,
    Map<String, String>? additionalHeaders,
  }) {
    return _performReq(
      method: 'GET',
      path: path,
      queryParams: query,
      additionalHeaders: additionalHeaders,
    );
  }

  Future<dynamic> post(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
  }) {
    return _performReq(
      method: 'POST',
      path: path,
      body: body,
      additionalHeaders: additionalHeaders,
    );
  }

  Future<dynamic> put(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
  }) {
    return _performReq(
      method: 'PUT',
      path: path,
      body: body,
      additionalHeaders: additionalHeaders,
    );
  }

  Future<dynamic> patch(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
  }) {
    return _performReq(
      method: 'PATCH',
      path: path,
      body: body,
      additionalHeaders: additionalHeaders,
    );
  }

  Future<dynamic> delete(
    String path, {
    Map<String, String>? query,
    Map<String, String>? additionalHeaders,
  }) {
    return _performReq(
      method: 'DELETE',
      path: path,
      queryParams: query,
      additionalHeaders: additionalHeaders,
    );
  }

  Future<dynamic> _performReq({
    required String method,
    required String path,
    dynamic body,
    Map<String, String>? queryParams,
    Map<String, String>? additionalHeaders,
  }) async {
    final request = await requestFactory.assembleRequest(
      method: method,
      path: path,
      signRequest: false,
      body: body,
      queryParams: queryParams,
      additionalHeaders: additionalHeaders,
    );
    return requestPerformer.performRequest(request);
  }
}

/// Base API that signs requests and retries once after a successful session
/// refresh when the server responds with 401 and [sessionExpiredErrorCode].
///
/// IMPORTANT: register implementations as singletons in the DI container so
/// the single-flight refresh completer is shared.
class AuthenticatedAPI extends BaseAPI {
  final AuthClient authClient;
  final String sessionExpiredErrorCode;

  Completer<bool>? _refreshCompleter;

  static const int _maxAttempts = 3;

  AuthenticatedAPI({
    required super.requestFactory,
    required super.requestPerformer,
    required this.authClient,
    this.sessionExpiredErrorCode = 'UNAUTHORIZED.SESSION_EXPIRED',
  });

  @override
  Future<dynamic> _performReq({
    required String method,
    required String path,
    dynamic body,
    Map<String, String>? queryParams,
    Map<String, String>? additionalHeaders,
    int attempt = 0,
  }) async {
    try {
      final request = await requestFactory.assembleRequest(
        method: method,
        path: path,
        signRequest: true,
        body: body,
        queryParams: queryParams,
        additionalHeaders: additionalHeaders,
      );
      return await requestPerformer.performRequest(request);
    } on APIException catch (e) {
      if (e.errorCode != 401) {
        rethrow;
      }

      final sessionExpired =
          e.errors?.any((error) => error.code == sessionExpiredErrorCode) ??
          false;
      if (!sessionExpired || attempt >= _maxAttempts - 1) {
        throw UnauthorizedException();
      }

      final refreshed = await _refreshSession();
      if (!refreshed) {
        throw UnauthorizedException();
      }

      return _performReq(
        method: method,
        path: path,
        body: body,
        queryParams: queryParams,
        additionalHeaders: additionalHeaders,
        attempt: attempt + 1,
      );
    }
  }

  Future<bool> _refreshSession() {
    final pending = _refreshCompleter;
    if (pending != null) {
      return pending.future;
    }
    final completer = Completer<bool>();
    _refreshCompleter = completer;
    () async {
      bool refreshed;
      try {
        refreshed = await authClient.refreshSession();
      } catch (_) {
        refreshed = false;
      }
      if (!completer.isCompleted) {
        completer.complete(refreshed);
      }
      if (identical(_refreshCompleter, completer)) {
        _refreshCompleter = null;
      }
    }();
    return completer.future;
  }
}
