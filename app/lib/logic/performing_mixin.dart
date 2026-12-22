import 'dart:collection';

import 'package:app_template/core/state/base_controller.dart';
import 'package:app_template/widgets/build_context_extensions.dart';

class PerformResult<T> {
  final T? value;
  final bool success;

  PerformResult({required this.value, required this.success});
}

mixin PerformingMixin<Error extends Exception>
    on SafeChangeNotifier, UIErrorMixin {
  final HashMap<String, bool> _underlying = HashMap();

  static const _default = 'default';

  bool getPerforming(String key) => _underlying[key] ?? false;

  bool get performing => getPerforming(_default);

  Future<PerformResult<T>> perform<T>(
    Future<T> Function() function, {
    String key = _default,
  }) async {
    _underlying[key] = true;
    notifyListeners();
    try {
      final result = await function();
      return PerformResult(value: result, success: true);
    } on Error catch (e) {
      this.showError(e.toString());
      return PerformResult(value: null, success: false);
    } finally {
      _underlying[key] = false;
      notifyListeners();
    }
  }
}
