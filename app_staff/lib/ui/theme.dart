import 'package:flutter/material.dart';

abstract final class StaffTokens {
  static const Color seed = Color(0xFFF5A623);
  static const double radius = 16;
}

ThemeData buildStaffTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: StaffTokens.seed,
    brightness: Brightness.dark,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StaffTokens.radius),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StaffTokens.radius),
        ),
      ),
    ),
  );
}
