import 'package:flutter/material.dart';

abstract final class AppColors {
  // Backgrounds
  static const background = Color(0xFF060607);
  static const surface = Color(0xFF19191B);
  static const surfaceElevated = Color(0xFF29292C);
  static const surfaceHigh = Color(0xFF3C3C3E);

  static const atmosphereBase = Color(0xFF060607);
  static const atmosphereGradient = RadialGradient(
    center: Alignment(0, -0.5),
    radius: 1,
    colors: [Color(0xFF060607), atmosphereBase],
  );

  // Brand
  static const accent = Color(0xFFA6F2E3);
  static const accentHover = Color(0xFF80DCCA);
  static const accentSubtle = Color(0x33A6F2E3);

  // Text
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB0B1B8);

  // Semantic
  static const error = Color(0xFFFFAAA5);
  static const errorSubtle = Color(0x33FFAAA5);
  static const success = Color(0xFFA6F2E3);
  static const successSubtle = Color(0x33A6F2E3);
}
