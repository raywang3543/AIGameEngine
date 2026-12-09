import 'package:flutter/material.dart';

import '../asset_paths.dart';

abstract final class GameTheme {
  static const spacing = 8.0;

  /// Uses Flutter's platform fallback for characters missing from the family.
  static ThemeData build({String? fontFamily}) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF168374),
      brightness: Brightness.dark,
    ),
    fontFamily: fontFamily,
    package: fontFamily == null ? null : AssetRef.packageName,
  );
}
