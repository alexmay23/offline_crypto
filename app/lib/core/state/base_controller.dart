import 'package:app_template/core/state/interfaces.dart';
import 'package:flutter/foundation.dart';

abstract class SafeChangeNotifier extends ChangeNotifier
    implements IDisposable {
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (disposed) {
      return;
    }
    super.notifyListeners();
  }
}
