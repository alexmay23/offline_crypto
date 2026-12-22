import 'package:flutter/material.dart';

class RouteComponent {
  final String name;
  final Map<String, String>? args;

  const RouteComponent({required this.name, this.args = const {}});

  @override
  String toString() => name;
}

abstract class PageBuilder<T> {
  Page<T> buildPage(RouteComponent component, LocalKey? key);
}

class DefaultPage<T> extends Page<T> {
  final WidgetBuilder builder;

  const DefaultPage({
    required this.builder,
    super.key,
    super.name,
    super.arguments,
  });

  @override
  Route<T> createRoute(BuildContext context) {
    return MaterialPageRoute<T>(builder: builder, settings: this);
  }
}
