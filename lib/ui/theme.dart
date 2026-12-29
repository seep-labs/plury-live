// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

/// Plury's colours, the same ones as in the logo.
abstract final class PluryColors {
  static const ink = Color(0xFF23304A);
  static const night = Color(0xFF141C2B);
  static const cream = Color(0xFFF6EEDF);
  static const paper = Color(0xFFFFFBF3);
  static const teal = Color(0xFF2F7F7A);
  static const tealOnDark = Color(0xFF6CC0B9);
  static const terracotta = Color(0xFFBF5733);
  static const terracottaOnDark = Color(0xFFE58560);
}

ThemeData pluryTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: PluryColors.teal, brightness: brightness).copyWith(
    primary: dark ? PluryColors.tealOnDark : PluryColors.teal,
    onPrimary: dark ? PluryColors.night : Colors.white,
    surface: dark ? PluryColors.night : PluryColors.cream,
    onSurface: dark ? PluryColors.cream : PluryColors.ink,
    onSurfaceVariant: dark ? const Color(0xFFB9C1D0) : const Color(0xFF4C5B76),
    // Boxes: quiet ones, and the one that holds the translation.
    surfaceContainerLow: dark ? const Color(0xFF1D2739) : PluryColors.paper,
    inverseSurface: dark ? const Color(0xFF2B3A56) : PluryColors.ink,
    onInverseSurface: PluryColors.cream,
    // The stop button.
    tertiary: dark ? PluryColors.terracottaOnDark : PluryColors.terracotta,
    onTertiary: dark ? PluryColors.night : Colors.white,
    outlineVariant: dark ? const Color(0xFF34425C) : const Color(0xFFDDD5C6),
  );
  final base = ThemeData(colorScheme: scheme);
  final text = base.textTheme;
  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.4),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(60),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
    ),
  );
}
