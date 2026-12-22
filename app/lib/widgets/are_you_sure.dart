import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/widgets/info_bottom_sheet.dart';
import 'package:flutter/material.dart';

Future<bool> areYouSure(
  BuildContext context,
  String actionName, {
  Widget? body,
  Color? actionColor,
  String? title,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    builder: (context) {
      final content = body ?? const SizedBox();
      void cancelAction() => Navigator.of(context).pop(false);
      void confirmAction() => Navigator.of(context).pop(true);
      return InfoBottomSheet(
        body: content,
        emoji: '🤔',
        title: title ?? context.l10n.areYouSureWantTo(actionName.toLowerCase()),
        primaryButton: ElevatedButton(
          onPressed: confirmAction,
          style: ElevatedButton.styleFrom(
            backgroundColor: actionColor ?? Theme.of(context).colorScheme.error,
          ),
          child: Text(actionName),
        ),
        secondaryButton: OutlinedButton(
          onPressed: cancelAction,
          child: Text(context.l10n.cancel),
        ),
      );
    },
  );
  return result ?? false;
}
