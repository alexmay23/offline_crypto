import 'package:app_template/l10n/build_context_l10n_extension.dart';
import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:flutter/material.dart';

class InfoBottomSheet extends StatelessWidget {
  final Widget body;
  final String? title;
  final bool safeAreaTop;
  final String? emoji;
  final Widget primaryButton;
  final Widget? secondaryButton;

  InfoBottomSheet({
    super.key,
    required this.body,
    required this.title,
    this.emoji = 'ℹ️',
    Widget? primaryButton,
    this.secondaryButton,
    this.safeAreaTop = true,
  }) : primaryButton =
           primaryButton ??
           Builder(
             builder: (context) {
               return ElevatedButton(
                 onPressed: () {
                   Navigator.of(context).pop();
                 },
                 child: Text(context.l10n.ok),
               );
             },
           );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: SafeArea(
        top: safeAreaTop,
        bottom: false,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20.0),
            color: Theme.of(context).colorScheme.surface,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              spacing: 16.0,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (emoji != null)
                  Center(
                    child: Text(
                      emoji!,
                      style: context.theme.textTheme.displayLarge!.copyWith(
                        fontSize: 50.0,
                      ),
                    ),
                  ),
                if (title != null)
                  Text(
                    title!,
                    style: context.theme.textTheme.labelLarge,
                    textAlign: TextAlign.center,
                  ),
                body,
                primaryButton,
                if (secondaryButton != null) secondaryButton!,
                SizedBox(height: MediaQuery.of(context).padding.bottom),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
