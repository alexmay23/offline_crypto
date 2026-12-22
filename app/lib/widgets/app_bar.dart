import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:flutter/material.dart';

class AppTopBar extends StatelessWidget {
  final Widget? leading;
  final Widget? trailing;
  final Widget? title;

  const AppTopBar({super.key, this.leading, this.trailing, this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: DefaultTextStyle(
        style: context.theme.textTheme.titleMedium!,
        child: Row(
          spacing: 16.0,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            leading ?? const SizedBox(width: 40.0, height: 40.0),
            Expanded(child: title ?? const SizedBox()),
            trailing ?? const SizedBox(width: 40.0, height: 40.0),
          ],
        ),
      ),
    );
  }
}

class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return _NavIconButton(
      icon: Icons.arrow_back_ios_new,
      onPressed: () => Navigator.of(context).pop(),
    );
  }
}

class AppCloseButton extends StatelessWidget {
  const AppCloseButton({super.key});

  @override
  Widget build(BuildContext context) {
    return _NavIconButton(
      icon: Icons.close,
      onPressed: () => Navigator.of(context).pop(),
    );
  }
}

class AppNavButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  const AppNavButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return _NavIconButton(icon: icon, onPressed: onPressed, tooltip: tooltip);
  }
}

class _NavIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  const _NavIconButton({required this.icon, this.onPressed, this.tooltip});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40.0,
      height: 40.0,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        icon: Icon(icon, size: 20.0),
      ),
    );
  }
}
