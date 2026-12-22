import 'package:app_template/core/models/snapshot.dart';
import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:flutter/material.dart';

class GoBackButton extends StatelessWidget {
  final VoidCallback? onTap;
  final String? title;

  const GoBackButton({super.key, this.onTap, this.title});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onTap ?? () => Navigator.of(context).pop(),
      child: Text(title ?? context.l10n.goBack),
    );
  }
}

sealed class FetchedObjectErrorWidget extends StatelessWidget {
  const FetchedObjectErrorWidget({super.key});

  static FetchedObjectErrorWidget fromError(
    BuildContext context, {
    required AppError error,
    VoidCallback? retry,
    Widget? additionalWidget,
  }) {
    switch (error.code) {
      case 403:
        return DefaultError(
          errorDescription: context.l10n.permissionDenied,
          additionalWidget: additionalWidget,
        );
      case 404:
        return DefaultError(
          errorDescription: context.l10n.notFound,
          additionalWidget: additionalWidget,
        );
      default:
        final currentAdditionalWidget =
            additionalWidget ??
            (retry == null
                ? null
                : Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: ElevatedButton(
                    onPressed: retry,
                    child: Text(context.l10n.retry),
                  ),
                ));
        return DefaultError(
          errorDescription: error.description ?? context.l10n.unknownError,
          additionalWidget: currentAdditionalWidget,
        );
    }
  }
}

class DefaultError extends FetchedObjectErrorWidget {
  final Widget? additionalWidget;
  final TextStyle? textStyle;
  final String errorDescription;

  const DefaultError({
    super.key,
    this.additionalWidget,
    this.textStyle,
    required this.errorDescription,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Center(
                child: Text(
                  errorDescription,
                  textAlign: TextAlign.center,
                  style: textStyle,
                ),
              ),
            ),
          ),
          if (additionalWidget != null) additionalWidget!,
        ],
      ),
    );
  }
}
