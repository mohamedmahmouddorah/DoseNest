import 'package:flutter/material.dart';

/// Central color palette for DoseNest.
///
/// Use these directly across the app to keep colors consistent:
/// `AppColors.teal`, `AppColors.background(context)`, etc.
class AppColors {
  const AppColors._();

  // Brand
  static const Color teal = Color(0xFF03A9A5);
  static const Color aqua = Color(0xFF38D9CB);
  static const Color navy = Color(0xFF0B1F34);
  static const Color white = Colors.white;

  // Status
  static const Color error = Color(0xFFE45D69);
  static const Color success = Color(0xFF2EBD85);
  static const Color warning = Color(0xFFF2A93B);

  // Light theme
  static const Color lightBackground = Color(0xFFF2F7FB);
  static const Color lightSurface = Colors.white;
  static const Color lightForeground = Color(0xFF10263B);
  static const Color lightMuted = Color(0xFF687C8D);
  static const Color lightField = Color(0xFFEAF1F6);
  static const Color lightBorder = Color(0xFFD7E5EF);

  // Dark theme
  static const Color darkBackground = Color(0xFF07131F);
  static const Color darkSurface = Color(0xFF101F2C);
  static const Color darkForeground = Color(0xFFF3F8FC);
  static const Color darkMuted = Color(0xFF9FB0BF);
  static const Color darkField = Color(0xFF1B2B39);
  static const Color darkBorder = Color(0xFF24384A);

  /// Helpers to pick the right color for the current theme.
  static Color background(BuildContext context) =>
      _isDark(context) ? darkBackground : lightBackground;

  static Color surface(BuildContext context) =>
      _isDark(context) ? darkSurface : lightSurface;

  static Color foreground(BuildContext context) =>
      _isDark(context) ? darkForeground : lightForeground;

  static Color muted(BuildContext context) =>
      _isDark(context) ? darkMuted : lightMuted;

  static Color field(BuildContext context) =>
      _isDark(context) ? darkField : lightField;

  static Color border(BuildContext context) =>
      _isDark(context) ? darkBorder : lightBorder;

  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}
