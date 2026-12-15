import 'package:flutter/material.dart';

class AppTheme {
  static const teal = Color(0xFF03A9A5);
  static const aqua = Color(0xFF38D9CB);
  static const navy = Color(0xFF0B1F34);

  static ThemeData get light => _createTheme(
    brightness: Brightness.light,
    background: const Color(0xFFF2F7FB),
    surface: Colors.white,
    foreground: const Color(0xFF10263B),
    muted: const Color(0xFF687C8D),
    field: const Color(0xFFEAF1F6),
  );

  static ThemeData get dark => _createTheme(
    brightness: Brightness.dark,
    background: const Color(0xFF07131F),
    surface: const Color(0xFF101F2C),
    foreground: const Color(0xFFF3F8FC),
    muted: const Color(0xFF9FB0BF),
    field: const Color(0xFF1B2B39),
  );

  static ThemeData _createTheme({
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color foreground,
    required Color muted,
    required Color field,
  }) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: teal,
      onPrimary: Colors.white,
      secondary: aqua,
      onSecondary: navy,
      error: const Color(0xFFE45D69),
      onError: Colors.white,
      surface: surface,
      onSurface: foreground,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: Typography.material2021().black.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        hintStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 17,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: teal, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE45D69)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE45D69), width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: brightness == Brightness.dark ? surface : navy,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
