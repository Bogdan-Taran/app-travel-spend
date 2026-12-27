import 'package:flutter/material.dart';

abstract final class AppColors {
  static const ink = Color(0xFF142238),
      muted = Color(0xFF667085),
      brand = Color(0xFFD6007D),
      hover = Color(0xFFBB006E),
      pressed = Color(0xFFA30060),
      blush = Color(0xFFFCE7F3),
      bg = Color(0xFFFAF8FA),
      border = Color(0xFFDCDDE5),
      soft = Color(0xFFF0EEF3),
      teal = Color(0xFF087F78),
      successBg = Color(0xFFE4F4EE),
      warning = Color(0xFF93520A),
      warningBg = Color(0xFFFFF1D8),
      danger = Color(0xFFBD3442),
      dangerBg = Color(0xFFFDEBED),
      focus = Color(0xFF3B5FD5);
}

ThemeData travelTheme({bool dark = false}) {
  final surface = dark ? const Color(0xFF1B273B) : Colors.white;
  final ink = dark ? const Color(0xFFF2F5FB) : AppColors.ink;
  final bg = dark ? const Color(0xFF111827) : AppColors.bg;
  final muted = dark ? const Color(0xFFA8B5C9) : AppColors.muted;
  final colors = ColorScheme.fromSeed(
    seedColor: AppColors.brand,
    primary: AppColors.brand,
    onPrimary: Colors.white,
    onSurfaceVariant: muted,
    surface: surface,
    onSurface: ink,
    brightness: dark ? Brightness.dark : Brightness.light,
    error: AppColors.danger,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    fontFamilyFallback: const ['NotoSansThai', 'NotoSansSC'],
    colorScheme: colors,
    scaffoldBackgroundColor: bg,
    visualDensity: VisualDensity.standard,
    textTheme: TextTheme(
      displaySmall: TextStyle(
        fontSize: 32,
        height: 1.25,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      headlineMedium: TextStyle(
        fontSize: 24,
        height: 1.33,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      bodyMedium: TextStyle(fontSize: 14, height: 1.55, color: ink),
      bodySmall: TextStyle(fontSize: 12, height: 1.5, color: muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
        shape: WidgetStatePropertyAll(shape),
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return AppColors.soft;
          if (states.contains(WidgetState.pressed)) return AppColors.pressed;
          if (states.contains(WidgetState.hovered)) return AppColors.hover;
          return AppColors.brand;
        }),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? AppColors.brand : surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : ink,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: shape,
        foregroundColor: dark ? const Color(0xFFFF78BA) : AppColors.brand,
        side: const BorderSide(color: AppColors.border),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.focus, width: 2),
      ),
      errorMaxLines: 3,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shadowColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: AppColors.brand,
      side: const BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: AppColors.blush,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontFamily: 'Roboto', fontSize: 12),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
  );
}
