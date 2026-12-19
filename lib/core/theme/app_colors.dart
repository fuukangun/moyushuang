import 'package:flutter/material.dart';

/// 方案 A「暖咖纸感」语义色板（PRD 7.5）。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.brand,
    required this.accent,
    required this.chip,
    required this.onBrand,
    required this.danger,
    required this.onDanger,
  });

  final Color background;
  final Color card;
  final Color ink;
  final Color muted;
  final Color line;
  final Color brand;
  final Color accent;
  final Color chip;
  final Color onBrand;
  final Color danger;
  final Color onDanger;

  Color get field => card;
  Color get track => chip;

  static const light = AppColors(
    background: Color(0xFFF7F2EA),
    card: Color(0xFFFFFDF9),
    ink: Color(0xFF2F241D),
    muted: Color(0xFF6F5E50),
    line: Color(0xFFE7DDD0),
    brand: Color(0xFF6F4E37),
    accent: Color(0xFFC8834A),
    chip: Color(0xFFF1E7DA),
    onBrand: Color(0xFFFFFDF9),
    danger: Color(0xFFB3402F),
    onDanger: Color(0xFFFFFDF9),
  );

  static const dark = AppColors(
    background: Color(0xFF1B1613),
    card: Color(0xFF26201C),
    ink: Color(0xFFF5EEE6),
    muted: Color(0xFFB3A496),
    line: Color(0xFF3A312B),
    brand: Color(0xFFC89B7B),
    accent: Color(0xFFE0A36B),
    chip: Color(0xFF3A2D25),
    onBrand: Color(0xFF1B1613),
    danger: Color(0xFFF08A78),
    onDanger: Color(0xFF1B1613),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? AppColors.light;

  @override
  AppColors copyWith({
    Color? background,
    Color? card,
    Color? ink,
    Color? muted,
    Color? line,
    Color? brand,
    Color? accent,
    Color? chip,
    Color? onBrand,
    Color? danger,
    Color? onDanger,
  }) {
    return AppColors(
      background: background ?? this.background,
      card: card ?? this.card,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      line: line ?? this.line,
      brand: brand ?? this.brand,
      accent: accent ?? this.accent,
      chip: chip ?? this.chip,
      onBrand: onBrand ?? this.onBrand,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      line: Color.lerp(line, other.line, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      chip: Color.lerp(chip, other.chip, t)!,
      onBrand: Color.lerp(onBrand, other.onBrand, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
    );
  }
}
