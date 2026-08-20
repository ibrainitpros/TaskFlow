import 'package:flutter/material.dart';

/// Semantic / brand colors shared across light and dark themes.
abstract final class AppColors {
  static const Color accent = Color(0xFF2F6FED);
  static const Color sidebarSelected = Color(0xFF2F6FED);
  static const Color sidebarSelectedText = Color(0xFFFFFFFF);

  /// Soft pastel task row highlights (light palette; adapt via [adaptHighlight]).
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

  /// Edge / link accent used on the flowchart canvas.
  static const Color edgeBlue = Color(0xFF3F74E0);

  /// Brightness-aware structural colors from the active [ThemeData].
  static TaskFlowColors of(BuildContext context) {
    return Theme.of(context).extension<TaskFlowColors>()!;
  }

  /// Softens stored pastel task colors so text stays readable on dark surfaces.
  static Color adaptHighlight(Color color, Brightness brightness) {
    if (brightness == Brightness.light) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness * 0.35).clamp(0.12, 0.28))
        .withSaturation((hsl.saturation * 0.85).clamp(0.0, 1.0))
        .toColor();
  }
}

/// Structural UI colors that flip with light / dark mode.
@immutable
class TaskFlowColors extends ThemeExtension<TaskFlowColors> {
  const TaskFlowColors({
    required this.background,
    required this.canvas,
    required this.sidebar,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.divider,
    required this.searchFill,
    required this.cardShadow,
    required this.gridDot,
    required this.edgeMuted,
    required this.dependencyLine,
  });

  final Color background;
  final Color canvas;
  final Color sidebar;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color divider;
  final Color searchFill;
  final Color cardShadow;
  final Color gridDot;
  final Color edgeMuted;
  final Color dependencyLine;

  static const light = TaskFlowColors(
    background: Color(0xFFFFFFFF),
    canvas: Color(0xFFF2F2F7),
    sidebar: Color(0xFFE8E8ED),
    textPrimary: Color(0xFF1C1C1E),
    textSecondary: Color(0xFF636366),
    textMuted: Color(0xFF8E8E93),
    divider: Color(0xFFD1D1D6),
    searchFill: Color(0xFFD8D8DE),
    cardShadow: Color(0x42000000),
    gridDot: Color(0xFFC8C8CC),
    edgeMuted: Color(0xB08E8E93),
    dependencyLine: Color(0xFF8E8E93),
  );

  static const dark = TaskFlowColors(
    background: Color(0xFF1C1C1E),
    canvas: Color(0xFF000000),
    sidebar: Color(0xFF2C2C2E),
    textPrimary: Color(0xFFF2F2F7),
    textSecondary: Color(0xFFAEAEB2),
    textMuted: Color(0xFF8E8E93),
    divider: Color(0xFF3A3A3C),
    searchFill: Color(0xFF3A3A3C),
    cardShadow: Color(0x66000000),
    gridDot: Color(0xFF48484A),
    edgeMuted: Color(0x998E8E93),
    dependencyLine: Color(0xFF8E8E93),
  );

  @override
  TaskFlowColors copyWith({
    Color? background,
    Color? canvas,
    Color? sidebar,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? divider,
    Color? searchFill,
    Color? cardShadow,
    Color? gridDot,
    Color? edgeMuted,
    Color? dependencyLine,
  }) {
    return TaskFlowColors(
      background: background ?? this.background,
      canvas: canvas ?? this.canvas,
      sidebar: sidebar ?? this.sidebar,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      divider: divider ?? this.divider,
      searchFill: searchFill ?? this.searchFill,
      cardShadow: cardShadow ?? this.cardShadow,
      gridDot: gridDot ?? this.gridDot,
      edgeMuted: edgeMuted ?? this.edgeMuted,
      dependencyLine: dependencyLine ?? this.dependencyLine,
    );
  }

  @override
  TaskFlowColors lerp(ThemeExtension<TaskFlowColors>? other, double t) {
    if (other is! TaskFlowColors) return this;
    return TaskFlowColors(
      background: Color.lerp(background, other.background, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      searchFill: Color.lerp(searchFill, other.searchFill, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      gridDot: Color.lerp(gridDot, other.gridDot, t)!,
      edgeMuted: Color.lerp(edgeMuted, other.edgeMuted, t)!,
      dependencyLine: Color.lerp(dependencyLine, other.dependencyLine, t)!,
    );
  }
}

extension TaskFlowColorsX on BuildContext {
  TaskFlowColors get colors => AppColors.of(this);
}
