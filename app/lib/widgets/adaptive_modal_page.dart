import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:flutter/material.dart';

class AdaptiveModalPage<T> extends Page<T> {
  final Offset? anchorPoint;
  final Color? barrierColor;
  final bool barrierDismissible;
  final String? barrierLabel;
  final bool useSafeArea;
  final double maxHeightCoefficient;
  final CapturedThemes? themes;
  final WidgetBuilder builder;

  const AdaptiveModalPage({
    required this.builder,
    this.anchorPoint,
    this.barrierColor = Colors.black87,
    this.barrierDismissible = true,
    this.barrierLabel,
    this.useSafeArea = true,
    this.maxHeightCoefficient = 0.6,
    this.themes,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  @override
  Route<T> createRoute(BuildContext context) {
    final radius = BorderRadius.circular(25.0);
    final barrierColor = this.barrierColor!;
    if (context.isWide) {
      return DialogRoute<T>(
        context: context,
        settings: this,
        builder:
            (context) => Center(
              child: SizedBox(
                height: 0.9 * context.height,
                width: context.width * 0.8,
                child: ClipRRect(borderRadius: radius, child: builder(context)),
              ),
            ),
        anchorPoint: anchorPoint,
        barrierColor: barrierColor,
        barrierDismissible: barrierDismissible,
        barrierLabel: barrierLabel,
        useSafeArea: useSafeArea,
        themes: themes,
      );
    }
    return ModalBottomSheetRoute<T>(
      settings: this,
      isScrollControlled: true,
      isDismissible: barrierDismissible,
      enableDrag: barrierDismissible,
      modalBarrierColor: barrierColor,
      builder:
          (context) => ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(25.0),
              topRight: Radius.circular(25.0),
            ),
            child: SizedBox(
              height: context.height * maxHeightCoefficient,
              child: builder(context),
            ),
          ),
      anchorPoint: anchorPoint,
      barrierLabel: barrierLabel,
      useSafeArea: useSafeArea,
    );
  }
}
