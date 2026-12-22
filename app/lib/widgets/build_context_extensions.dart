import 'dart:math';

import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/core/routing/app_router.dart';
import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/widgets/info_bottom_sheet.dart';
import 'package:flutter/material.dart';

typedef ShowErrorFn = void Function(String);

mixin UIErrorMixin {
  late ShowErrorFn showError;
}

Future<void> showError(
  BuildContext context,
  String error, [
  String? title,
]) async {
  if (!context.mounted) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return InfoBottomSheet(
        emoji: '⚠️',
        body: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Text(error, textAlign: TextAlign.center),
        ),
        title: title ?? context.l10n.errorHappened,
      );
    },
  );
}

Future<void> showInfoWidget(
  BuildContext context,
  Widget widget, [
  String? title,
]) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return InfoBottomSheet(body: widget, title: title);
    },
  );
}

Future<void> showInfo(BuildContext context, String info, [String? title]) {
  return showInfoWidget(
    context,
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0),
      child: Text(info, textAlign: TextAlign.center),
    ),
    title,
  );
}

T flexSize<T extends num>(
  double width,
  T minValue,
  T maxValue,
  double lowerBound,
  double upperBound,
) {
  if (width <= lowerBound) {
    return minValue;
  }
  if (width >= upperBound) {
    return maxValue;
  }
  final bounded = max(min(width, upperBound), lowerBound);
  final k = (bounded - lowerBound) / (upperBound - lowerBound);
  final value = minValue + (maxValue - minValue) * k;
  return value as T;
}

extension BuildContextExtension on BuildContext {
  bool get isWide => MediaQuery.of(this).size.width > 600.0;
  double get width => MediaQuery.of(this).size.width;
  double get height => MediaQuery.of(this).size.height;

  double flexMobileSize(double minValue, double maxValue) =>
      flexSize(width, minValue, maxValue, 320.0, 428.0);

  AppRouter get router => get<AppRouter>();

  ThemeData get theme => Theme.of(this);

  T withErrorHandling<T extends UIErrorMixin>(T controller) {
    controller.showError = (error) {
      showError(this, error);
    };
    return controller;
  }
}
