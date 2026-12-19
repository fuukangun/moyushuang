import 'package:flutter/material.dart';

import 'app_colors.dart';

class AppTheme {
  static const _tabular = [FontFeature.tabularFigures()];

  static ThemeData light() => _build(AppColors.light, Brightness.light);
  static ThemeData dark() => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors c, Brightness brightness) {
    TextStyle base(double size, FontWeight weight, {Color? color}) => TextStyle(
          fontSize: size,
          fontWeight: weight,
          color: color ?? c.ink,
          height: 1.4,
          fontFeatures: _tabular,
        );

    final textTheme = TextTheme(
      headlineSmall: base(22, FontWeight.w500),
      titleLarge: base(22, FontWeight.w500),
      titleMedium: base(16, FontWeight.w500),
      titleSmall: base(15, FontWeight.w500),
      bodyLarge: base(14, FontWeight.w400),
      bodyMedium: base(14, FontWeight.w400),
      bodySmall: base(12, FontWeight.w400, color: c.muted),
      labelLarge: base(14, FontWeight.w500),
      labelMedium: base(12, FontWeight.w500),
      labelSmall: base(11, FontWeight.w500),
    );

    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.brand,
      onPrimary: c.onBrand,
      secondary: c.accent,
      onSecondary: c.onBrand,
      error: c.danger,
      onError: c.onDanger,
      surface: c.card,
      onSurface: c.ink,
      surfaceContainerHighest: c.chip,
      outline: c.line,
      outlineVariant: c.line,
      shadow: Colors.transparent,
      scrim: Colors.black,
      inverseSurface: c.ink,
      onInverseSurface: c.background,
      inversePrimary: c.accent,
      surfaceTint: Colors.transparent,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c.line, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      canvasColor: c.background,
      splashFactory: InkRipple.splashFactory,
      extensions: [c],
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      dividerColor: c.line,
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: c.ink, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: base(15, FontWeight.w500),
        iconTheme: IconThemeData(color: c.ink, size: 22),
      ),
      cardTheme: CardThemeData(
        color: c.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.line, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.field,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        hintStyle: base(14, FontWeight.w400, color: c.muted),
        labelStyle: base(14, FontWeight.w400, color: c.muted),
        floatingLabelStyle: base(12, FontWeight.w400, color: c.muted),
        errorStyle: base(12, FontWeight.w400, color: c.danger),
        errorMaxLines: 2,
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: c.brand, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: c.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: c.danger, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.brand,
          foregroundColor: c.onBrand,
          disabledBackgroundColor: c.brand.withValues(alpha: 0.35),
          disabledForegroundColor: c.onBrand.withValues(alpha: 0.7),
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: base(15, FontWeight.w500, color: c.onBrand),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.ink,
          backgroundColor: c.card,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: c.line, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: base(15, FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.brand,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          textStyle: base(14, FontWeight.w500, color: c.brand),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: base(17, FontWeight.w500),
        contentTextStyle: base(14, FontWeight.w400, color: c.muted),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalBarrierColor: Colors.black.withValues(alpha: 0.42),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        showDragHandle: false,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.card,
        selectedColor: c.brand,
        disabledColor: c.chip,
        side: BorderSide(color: c.line, width: 1),
        labelStyle: base(12, FontWeight.w500, color: c.muted),
        secondaryLabelStyle: base(12, FontWeight.w500, color: c.onBrand),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: const StadiumBorder(),
        showCheckmark: false,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.brand,
        foregroundColor: c.onBrand,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: c.card,
        headerForegroundColor: c.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: c.muted),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: c.brand),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.line, width: 1),
        ),
        textStyle: base(14, FontWeight.w400),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.brand,
        linearTrackColor: c.track,
        circularTrackColor: c.chip,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.muted,
        textColor: c.ink,
        titleTextStyle: base(14, FontWeight.w400),
        subtitleTextStyle: base(12, FontWeight.w400, color: c.muted),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.onBrand : c.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.brand : c.chip,
        ),
      ),
    );
  }
}
