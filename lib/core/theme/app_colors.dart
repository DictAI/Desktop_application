import 'package:flutter/material.dart';

abstract final class AppColors {
  // Backgrounds
  static const background = Color(0xFF0A0A0A);
  static const surface = Color(0xFF1C1C1E);
  static const surfaceElevated = Color(0xFF2C2C2E);
  static const surfaceHigh = Color(0xFF3C3C3E);

  static const atmosphereBase = Color(0xFF10101C);
  static const atmosphereGradient = RadialGradient(
    center: Alignment(0, -0.5),
    radius: 1,
    colors: [Color(0xFF22203E), atmosphereBase],
  );

  // Brand
  static const accent = Color(0xFF5E5CE6);
  static const accentHover = Color(0xFF4E4CD6);
  static const accentSubtle = Color(0x335E5CE6);

  // Text
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF8E8E93);

  // Semantic
  static const error = Color(0xFFFF3B30);
  static const errorSubtle = Color(0x33FF3B30);
  static const success = Color(0xFF30D158);
  static const successSubtle = Color(0x3330D158);
}
