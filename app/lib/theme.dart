import 'package:app_template/core/di/dependency_holder.dart';
import 'package:app_template/core/state/base_controller.dart';
import 'package:app_template/logic/services/preferences_service.dart';
import 'package:app_template/widgets/app_card.dart';
import 'package:flutter/material.dart';

extension BrightnessExtension on Brightness {
  T aware<T>({required T Function() light, required T Function() dark}) {
    return this == Brightness.light ? light() : dark();
  }

  T awareValue<T>({required T light, required T dark}) {
    return this == Brightness.light ? light : dark;
  }
}

abstract class _LightColors {
  static const primary = Color(0xFF3A7D5C);
  static const onPrimary = Color(0xFFFFFFFF);
  static const error = Color(0xFFC04E4E);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF1B1B1F);
  static const placeholder = Color(0xFF9A9AA2);
  static const disabled = Color(0xFFF0F0F2);

  static const cardColors = [
    Color(0xFFFBF5E8),
    Color(0xFFE6F5F9),
    Color(0xFFEFF2F8),
    Color(0xFFFFEFE2),
  ];
}

abstract class _DarkColors {
  static const primary = Color(0xFF96C09F);
  static const onPrimary = Color(0xFF121212);
  static const error = Color(0xFFE07A7A);
  static const surface = Color(0xFF121212);
  static const text = Color(0xFFFFFFFF);
  static const placeholder = Color(0xFF8A8A90);
  static const disabled = Color(0xFF242424);

  static const cardColors = [
    Color(0xFF2A2620),
    Color(0xFF1E2A2E),
    Color(0xFF22252C),
    Color(0xFF2B2420),
  ];
}

TextTheme _buildTextTheme(Brightness brightness) {
  final color = brightness.awareValue(
    light: _LightColors.text,
    dark: _DarkColors.text,
  );
  return TextTheme(
    displayLarge: TextStyle(
      color: color,
      fontSize: 64,
      fontWeight: FontWeight.w900,
    ),
    displayMedium: TextStyle(
      color: color,
      fontSize: 40,
      fontWeight: FontWeight.w400,
    ),
    displaySmall: TextStyle(
      color: color,
      fontSize: 12,
      fontWeight: FontWeight.w400,
    ),
    headlineLarge: TextStyle(
      color: color,
      fontSize: 40,
      fontWeight: FontWeight.w600,
    ),
    headlineMedium: TextStyle(
      color: color,
      fontSize: 32,
      fontWeight: FontWeight.w600,
    ),
    headlineSmall: TextStyle(
      color: color,
      fontSize: 28,
      fontWeight: FontWeight.w600,
    ),
    titleLarge: TextStyle(
      color: color,
      fontSize: 24,
      fontWeight: FontWeight.w600,
    ),
    titleMedium: TextStyle(
      color: color,
      fontSize: 18,
      fontWeight: FontWeight.w600,
    ),
    titleSmall: TextStyle(
      color: color,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: TextStyle(
      color: color,
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
    bodyMedium: TextStyle(
      color: color,
      fontSize: 16,
      fontWeight: FontWeight.w400,
    ),
    bodySmall: TextStyle(
      color: color,
      fontSize: 14,
      fontWeight: FontWeight.w400,
    ),
    labelLarge: TextStyle(
      color: color,
      fontSize: 18,
      fontWeight: FontWeight.w500,
    ),
    labelMedium: TextStyle(
      color: color,
      fontSize: 14,
      fontWeight: FontWeight.w500,
    ),
    labelSmall: TextStyle(
      color: color,
      fontSize: 10,
      fontWeight: FontWeight.w700,
    ),
  );
}

ThemeData _buildMaterialTheme(Brightness brightness) {
  final primary = brightness.awareValue(
    light: _LightColors.primary,
    dark: _DarkColors.primary,
  );
  final onPrimary = brightness.awareValue(
    light: _LightColors.onPrimary,
    dark: _DarkColors.onPrimary,
  );
  final error = brightness.awareValue(
    light: _LightColors.error,
    dark: _DarkColors.error,
  );
  final surface = brightness.awareValue(
    light: _LightColors.surface,
    dark: _DarkColors.surface,
  );
  final placeholder = brightness.awareValue(
    light: _LightColors.placeholder,
    dark: _DarkColors.placeholder,
  );
  final disabled = brightness.awareValue(
    light: _LightColors.disabled,
    dark: _DarkColors.disabled,
  );
  final textColor = brightness.awareValue(
    light: _LightColors.text,
    dark: _DarkColors.text,
  );
  final textTheme = _buildTextTheme(brightness);

  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
      primary: primary,
      error: error,
      surface: surface,
    ),
    scaffoldBackgroundColor: surface,
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      fillColor: WidgetStateProperty.all(primary),
      checkColor: WidgetStateProperty.all(onPrimary),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: textColor,
        padding: EdgeInsets.zero,
        splashFactory: NoSplash.splashFactory,
        minimumSize: const Size(24.0, 24.0),
        maximumSize: const Size(24.0, 24.0),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        splashFactory: NoSplash.splashFactory,
        backgroundColor: WidgetStateProperty.all(const Color(0x00000000)),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return placeholder;
          }
          return primary;
        }),
        minimumSize: WidgetStateProperty.all(const Size(100.0, 48.0)),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: disabled, width: 2.0);
          }
          return BorderSide(color: primary, width: 2.0);
        }),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(30.0)),
        ),
        elevation: WidgetStateProperty.all(0),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: disabled,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(40)),
        borderSide: BorderSide.none,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(40)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(40)),
        borderSide: BorderSide(color: primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      hintStyle: textTheme.bodyLarge!.copyWith(color: placeholder),
      labelStyle: textTheme.bodyLarge!.copyWith(color: placeholder),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.all(const Color(0x00000000)),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return disabled;
          }
          return primary;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return placeholder;
          }
          return onPrimary;
        }),
        minimumSize: WidgetStateProperty.all(const Size(100.0, 48.0)),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(30.0)),
        ),
        elevation: WidgetStateProperty.all(0),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: disabled,
      elevation: 0.0,
      behavior: SnackBarBehavior.floating,
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: textColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        splashFactory: NoSplash.splashFactory,
        textStyle: textTheme.labelMedium!.copyWith(
          decoration: TextDecoration.underline,
        ),
        foregroundColor: placeholder,
      ),
    ),
    textTheme: textTheme,
    iconTheme: IconThemeData(color: primary),
    extensions: [
      AppCardTheme(
        colors: brightness.awareValue(
          light: _LightColors.cardColors,
          dark: _DarkColors.cardColors,
        ),
      ),
    ],
  );
}

class ThemeManager extends SafeChangeNotifier implements DependencyResolvable {
  final PreferencesService _preferencesService;

  ThemeMode _mode;

  late final lightTheme = _buildMaterialTheme(Brightness.light);
  late final darkTheme = _buildMaterialTheme(Brightness.dark);

  ThemeManager({required PreferencesService preferencesService})
    : _preferencesService = preferencesService,
      _mode = preferencesService.currentThemeMode;

  ThemeMode get mode => _mode;

  Future<void> setThemeMode(ThemeMode mode) {
    _mode = mode;
    notifyListeners();
    return _preferencesService.setThemeMode(mode);
  }
}
