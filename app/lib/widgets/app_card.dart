import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:flutter/material.dart';

class AppCardTheme extends ThemeExtension<AppCardTheme> {
  final List<Color> colors;

  const AppCardTheme({required this.colors});

  @override
  AppCardTheme copyWith({List<Color>? colors}) {
    return AppCardTheme(colors: colors ?? this.colors);
  }

  @override
  AppCardTheme lerp(ThemeExtension<AppCardTheme>? other, double t) {
    if (other is! AppCardTheme) {
      return this;
    }
    return AppCardTheme(
      colors: [
        for (var i = 0; i < colors.length; i++)
          Color.lerp(
                colors[i],
                i < other.colors.length ? other.colors[i] : colors[i],
                t,
              ) ??
              colors[i],
      ],
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final int colorIndex;
  final EdgeInsetsGeometry padding;

  const AppCard({
    super.key,
    required this.child,
    this.colorIndex = 0,
    this.padding = const EdgeInsets.all(16.0),
  });

  @override
  Widget build(BuildContext context) {
    final colors =
        Theme.of(context).extension<AppCardTheme>()?.colors ?? const [];
    final color =
        colors.isEmpty
            ? context.theme.colorScheme.surfaceContainerHighest
            : colors[colorIndex % colors.length];
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20.0),
      ),
      padding: padding,
      child: child,
    );
  }
}
