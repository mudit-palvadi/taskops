import 'package:flutter/material.dart';

/// "Mission Console" palette. Dark-only; never derive these from a seed.
abstract final class OpsColors {
  // Surfaces.
  static const Color space = Color(0xFF0B0D17);
  static const Color panel = Color(0xFF171B2E);
  static const Color raised = Color(0xFF1F2540);

  // Brand.
  static const Color cyan = Color(0xFF38FEDC);
  static const Color yellow = Color(0xFFF5F557);
  static const Color purple = Color(0xFF6B2FBB);
  static const Color red = Color(0xFFC51111);
  static const Color lime = Color(0xFF50EF39);
  static const Color blue = Color(0xFF132ED1);
  static const Color pink = Color(0xFFED54BA);
  static const Color orange = Color(0xFFEF7D0D);
  static const Color gold = Color(0xFFE8B23A);

  // Tints.
  static const Color cyanDim = Color(0xFF12333A);
  static const Color yellowDim = Color(0xFF33331A);
  static const Color purpleDim = Color(0xFF2A1440);
  static const Color redDim = Color(0xFF3A0D0D);

  // Text.
  static const Color text = Color(0xFFF2F5FF);
  static const Color muted = Color(0xFF97A2C8);
  static const Color redText = Color(0xFFFFD9D9);

  // Lines and accents.
  static const Color bevel = Color(0xFF3C4666);
  static const Color outlineVariant = Color(0xFF2A3150);
  static const Color outline = Color(0xFF0A0C16);
  static const Color visor = Color(0xFFA8D8FF);
  static const Color shadow = Color(0xFF070912);

  // Disabled.
  static const Color disabled = Color(0xFF3A3F55);
  static const Color disabledText = Color(0xFF6E7694);
}

/// Phone-scale geometry: roughly half of the reference board.
abstract final class OpsRadii {
  static const double panel = 24;
  static const double button = 16;
  static const double pill = 999;
  static const double outlineWidth = 3;
  static const double bevelWidth = 2;
  static const double pressedTravel = 3;
}

/// Hard, blur-free console shadows.
abstract final class OpsShadows {
  static const List<BoxShadow> hard = [
    BoxShadow(color: OpsColors.shadow, offset: Offset(0, 6), blurRadius: 0),
  ];

  static const List<BoxShadow> pressed = [
    BoxShadow(color: OpsColors.shadow, offset: Offset(0, 3), blurRadius: 0),
  ];
}

/// Type scale. Fredoka is a variable font, so weights travel as variations.
abstract final class OpsType {
  static const String displayFamily = 'Fredoka';
  static const String monoFamily = 'SpaceMono';

  static const List<FontVariation> _semiBold = [FontVariation('wght', 600)];
  static const List<FontVariation> _bold = [FontVariation('wght', 700)];

  static const TextStyle displayLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 40,
    fontWeight: FontWeight.w700,
    fontVariations: _bold,
    letterSpacing: 0.5,
    height: 1.1,
    color: OpsColors.text,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: displayFamily,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    fontVariations: _bold,
    letterSpacing: -0.4,
    height: 1.1,
    color: OpsColors.text,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: displayFamily,
    fontSize: 24,
    fontWeight: FontWeight.w600,
    fontVariations: _semiBold,
    color: OpsColors.text,
  );

  static const TextStyle titleLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 21,
    fontWeight: FontWeight.w600,
    fontVariations: _semiBold,
    color: OpsColors.text,
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: displayFamily,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    fontVariations: _semiBold,
    letterSpacing: -0.3,
    color: OpsColors.text,
  );

  static const TextStyle titleSmall = TextStyle(
    fontFamily: displayFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    fontVariations: _semiBold,
    color: OpsColors.text,
  );

  static const TextStyle labelLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    fontVariations: _semiBold,
    letterSpacing: 1.0,
    color: OpsColors.text,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    color: OpsColors.text,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    color: OpsColors.text,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    color: OpsColors.text,
  );

  /// Timers and countdowns, in yellow.
  static const TextStyle timer = TextStyle(
    fontFamily: monoFamily,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    height: 1,
    color: OpsColors.yellow,
  );

  /// Claim codes, passcodes and other spaced-out codes.
  static const TextStyle code = TextStyle(
    fontFamily: monoFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    letterSpacing: 6,
    color: OpsColors.text,
  );
}
