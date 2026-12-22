import 'package:app_template/core/di/dependency_holder.dart';
import 'package:flutter/widgets.dart';

abstract class AppRouter extends DependencyResolvable {
  RouterConfig<Object> get config;

  bool get isSingleScreen;

  Future<T?> pushNamed<T>(
    String name, {
    Map<String, String>? pathParameters,
    Map<String, String>? queryParameters,
  });

  void replace(String path);

  void go(String? redirect);
}
