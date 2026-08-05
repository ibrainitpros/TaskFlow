import 'package:flutter/material.dart';

/// TaskFlow color tokens matching the Taskheat-inspired light UI.
abstract final class AppColors {
  static const Color background = Color(0xFFFFFFFF);
  static const Color canvas = Color(0xFFF2F2F7);
  static const Color sidebar = Color(0xFFE8E8ED);
  static const Color sidebarSelected = Color(0xFF2F6FED);
  static const Color sidebarSelectedText = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF1C1C1E);
  static const Color textSecondary = Color(0xFF8E8E93);
  static const Color textMuted = Color(0xFFAEAEB2);
  static const Color divider = Color(0xFFD1D1D6);
  static const Color searchFill = Color(0xFFD8D8DE);
  static const Color accent = Color(0xFF2F6FED);

  /// Soft pastel task row highlights (for later list/flowchart steps).
  static const Color pastelGreen = Color(0xFFD8F0D8);
  static const Color pastelBlue = Color(0xFFD6E8F8);
  static const Color pastelRed = Color(0xFFF5D6D6);
  static const Color pastelYellow = Color(0xFFF5F0D0);
  static const Color pastelOrange = Color(0xFFF5E0D0);

  /// Tag colors
  static const Color tagGreen = Color(0xFF34C759);
  static const Color tagRed = Color(0xFFFF3B30);
  static const Color tagBlue = Color(0xFF007AFF);
  static const Color tagOrange = Color(0xFFFF9500);
  static const Color tagPurple = Color(0xFFAF52DE);
}
