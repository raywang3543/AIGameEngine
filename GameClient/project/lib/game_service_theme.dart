import 'package:flutter/material.dart';

abstract final class GameServiceTheme {
  // These colors match GameService's portal.css.
  static const canvas = Color(0xFF071024);
  static const surface = Color(0xFF121F36);
  static const edge = Color(0xFF536784);
  static const _ink = Color(0xFFF5F2E9);
  static const _muted = Color(0xFFADBED8);
  static const _accent = Color(0xFF40C7FF);
  static const _backdrop = Color(0xC7020814);

  static final data = ThemeData(
    colorScheme: const ColorScheme.dark(
      primary: _accent,
      onPrimary: Color(0xFF041322),
      secondary: _accent,
      surface: surface,
      onSurface: _ink,
      onSurfaceVariant: _muted,
      outline: edge,
      error: Color(0xFFFFC0C9),
    ),
    scaffoldBackgroundColor: canvas,
    canvasColor: canvas,
    cardTheme: const CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      barrierColor: _backdrop,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Color(0xFF0C172B),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: _ink,
        disabledForegroundColor: _muted.withValues(alpha: 0.45),
      ),
    ),
  );
}
