import 'package:flutter/widgets.dart';
import 'package:flutter_simple_dependency_injection/injector.dart';

/// Marker interface for types that may be resolved from [BuildContext] with
/// `context.get<T>()`.
abstract class DependencyResolvable {}

extension DependencyHolderExtension on BuildContext {
  T get<T extends DependencyResolvable>({String? key}) =>
      DependencyHolder.getFrom(this).injector.get<T>(key: key);
}

class DependencyHolder extends InheritedWidget {
  final Injector injector;

  const DependencyHolder({
    super.key,
    required this.injector,
    required super.child,
  });

  static DependencyHolder getFrom(BuildContext context) {
    final result =
        context
                .getElementForInheritedWidgetOfExactType<DependencyHolder>()
                ?.widget
            as DependencyHolder;
    return result;
  }

  @override
  bool updateShouldNotify(DependencyHolder oldWidget) {
    return false;
  }
}
