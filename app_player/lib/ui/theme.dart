import 'package:flutter/material.dart';

import 'tokens.dart';

/// Design tokens for the participant app. One place for colour, radius, and type.
abstract final class AppTokens {
  static const Color seed = OpsColors.cyan;
  static const double radius = OpsRadii.panel;
  static const double gutter = 16;
}

/// Builds the dark-only "Mission Console" theme. Explicit colours, no seed
/// derivation: every M3 slot is pinned by the design tokens.
ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: OpsColors.cyan,
    onPrimary: OpsColors.outline,
    primaryContainer: OpsColors.cyanDim,
    onPrimaryContainer: OpsColors.text,
    secondary: OpsColors.yellow,
    onSecondary: OpsColors.outline,
    secondaryContainer: OpsColors.yellowDim,
    onSecondaryContainer: OpsColors.text,
    tertiary: OpsColors.purple,
    onTertiary: OpsColors.text,
    tertiaryContainer: OpsColors.purpleDim,
    onTertiaryContainer: OpsColors.text,
    error: OpsColors.red,
    onError: OpsColors.text,
    errorContainer: OpsColors.redDim,
    onErrorContainer: OpsColors.redText,
    surface: OpsColors.space,
    onSurface: OpsColors.text,
    surfaceDim: OpsColors.space,
    surfaceBright: OpsColors.raised,
    surfaceContainerLowest: OpsColors.space,
    surfaceContainerLow: OpsColors.panel,
    surfaceContainer: OpsColors.raised,
    surfaceContainerHigh: OpsColors.raised,
    surfaceContainerHighest: OpsColors.raised,
    onSurfaceVariant: OpsColors.muted,
    outline: OpsColors.bevel,
    outlineVariant: OpsColors.outlineVariant,
    shadow: OpsColors.shadow,
    scrim: OpsColors.shadow,
    inverseSurface: OpsColors.text,
    onInverseSurface: OpsColors.space,
    inversePrimary: OpsColors.cyanDim,
    surfaceTint: Colors.transparent,
  );

  const textTheme = TextTheme(
    displayLarge: OpsType.displayLarge,
    headlineMedium: OpsType.headlineMedium,
    headlineSmall: OpsType.headlineSmall,
    titleLarge: OpsType.titleLarge,
    titleMedium: OpsType.titleMedium,
    titleSmall: OpsType.titleSmall,
    labelLarge: OpsType.labelLarge,
    bodyLarge: OpsType.bodyLarge,
    bodyMedium: OpsType.bodyMedium,
    bodySmall: OpsType.bodySmall,
  );

  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
    side: BorderSide(color: OpsColors.outline, width: OpsRadii.outlineWidth),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: OpsColors.space,
    shadowColor: OpsColors.shadow,
    disabledColor: OpsColors.disabledText,
    textTheme: textTheme,
    cardTheme: const CardThemeData(
      color: OpsColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.panel)),
        side: BorderSide(
          color: OpsColors.outline,
          width: OpsRadii.outlineWidth,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: OpsColors.cyan,
        foregroundColor: OpsColors.outline,
        disabledBackgroundColor: OpsColors.disabled,
        disabledForegroundColor: OpsColors.disabledText,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        minimumSize: const Size(0, 52),
        textStyle: OpsType.labelLarge.copyWith(
          fontSize: 16,
          letterSpacing: 0.5,
        ),
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: OpsColors.raised,
        foregroundColor: OpsColors.text,
        disabledBackgroundColor: OpsColors.disabled,
        disabledForegroundColor: OpsColors.disabledText,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        minimumSize: const Size(0, 52),
        textStyle: OpsType.labelLarge,
        side: const BorderSide(color: OpsColors.bevel, width: 2.5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: OpsColors.muted,
        disabledForegroundColor: OpsColors.disabledText,
        textStyle: OpsType.labelLarge,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: OpsColors.muted,
        disabledForegroundColor: OpsColors.disabledText,
        highlightColor: OpsColors.cyan.withValues(alpha: 0.12),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: OpsColors.cyan,
      foregroundColor: OpsColors.outline,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      disabledElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(
          color: OpsColors.outline,
          width: OpsRadii.outlineWidth,
        ),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: OpsColors.raised,
      selectedColor: OpsColors.cyanDim,
      disabledColor: OpsColors.disabled,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
      side: BorderSide(color: OpsColors.bevel, width: 2.5),
      shape: StadiumBorder(
        side: BorderSide(color: OpsColors.bevel, width: 2.5),
      ),
      labelStyle: OpsType.labelLarge,
      secondaryLabelStyle: OpsType.labelLarge,
      iconTheme: IconThemeData(color: OpsColors.muted, size: 16),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: OpsColors.raised,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        borderSide: BorderSide(
          color: OpsColors.bevel,
          width: OpsRadii.bevelWidth,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        borderSide: BorderSide(
          color: OpsColors.bevel,
          width: OpsRadii.bevelWidth,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        borderSide: BorderSide(color: OpsColors.cyan, width: 2.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        borderSide: BorderSide(
          color: OpsColors.red,
          width: OpsRadii.bevelWidth,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        borderSide: BorderSide(color: OpsColors.red, width: 2.5),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        borderSide: BorderSide(
          color: OpsColors.disabled,
          width: OpsRadii.bevelWidth,
        ),
      ),
      labelStyle: TextStyle(color: OpsColors.muted),
      floatingLabelStyle: TextStyle(color: OpsColors.cyan),
      hintStyle: TextStyle(color: OpsColors.muted),
      errorStyle: TextStyle(color: OpsColors.red),
      prefixIconColor: OpsColors.muted,
      suffixIconColor: OpsColors.muted,
      iconColor: OpsColors.muted,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: OpsColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: OpsType.titleLarge,
      iconTheme: IconThemeData(color: OpsColors.muted),
      actionsIconTheme: IconThemeData(color: OpsColors.muted),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: OpsColors.panel,
      modalBackgroundColor: OpsColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(OpsRadii.panel),
        ),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: OpsColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.panel)),
        side: BorderSide(
          color: OpsColors.outline,
          width: OpsRadii.outlineWidth,
        ),
      ),
      titleTextStyle: OpsType.headlineSmall,
      contentTextStyle: OpsType.bodyLarge,
      iconColor: OpsColors.gold,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: OpsColors.raised,
      contentTextStyle: TextStyle(color: OpsColors.text, fontSize: 14),
      actionTextColor: OpsColors.cyan,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
        side: BorderSide(color: OpsColors.outline, width: 2.5),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: OpsColors.outlineVariant,
      thickness: 1.5,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: OpsColors.cyan,
      linearTrackColor: OpsColors.raised,
      circularTrackColor: OpsColors.raised,
      refreshBackgroundColor: OpsColors.panel,
    ),
  );
}
