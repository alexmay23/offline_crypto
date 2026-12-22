import 'package:flutter/foundation.dart';

/// Central sink for uncaught errors from `runZonedGuarded` and Flutter.
///
/// Replace the debug logging with your crash reporting integration. Never log
/// auth tokens, secrets, or personal data.
class GlobalExceptionHandlerService {
  void handleException(Object exception, StackTrace stackTrace) {
    if (kDebugMode) {
      debugPrint('Unhandled exception: $exception');
      debugPrint(stackTrace.toString());
    }
    // TODO: report exception to your crash reporting backend.
  }
}
