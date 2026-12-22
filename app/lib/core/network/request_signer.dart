import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

abstract class RequestSigner {
  Future<http.Request> signRequest(http.Request request);
}

class NoRequestSigner implements RequestSigner {
  const NoRequestSigner();

  @override
  Future<http.Request> signRequest(http.Request request) {
    return SynchronousFuture(request);
  }
}
