import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const Color cream = Color(0xFFF5F5DC);
  static const Color paper = Color(0xFFFAF8EA);
  static const Color ink = Color(0xFF1F2A4D);
  /// Alias histórico: las pantallas existentes siguen leyendo [navy].
  static const Color navy = ink;
  static const Color text = Color(0xFF26251F);
  static const Color secondary = Color(0xFF66604F);
  static const Color sepia = Color(0xFF74664A);
  static const Color success = Color(0xFF44614A);
  static const Color error = Color(0xFF8F372B);
  static const Color divider = Color(0xFFC9C9AC);
  static const Color card = paper;
  static const Color trail = Color(0xFFB8954A);

  static const String displayFamily = 'Playfair Display';
  static const String storyFamily = 'Source Serif 4';
  static const String uiFamily = 'Source Sans 3';

  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;
  static const double spaceXxl = 48;

  static const double radius = 2;
  static const double radiusSm = 2;
  static const double radiusMd = 2;
  static const double radiusLg = 2;
  static const double radiusSheet = 16;

  /// Sombra estándar para tarjetas y marcadores en el mapa.
  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x22000000),
    blurRadius: 10,
    offset: Offset(0, 4),
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: displayFamily,
    fontWeight: FontWeight.w500,
    fontSize: 34,
    height: 40 / 34,
    color: ink,
  );

  static const TextStyle milestoneTitle = TextStyle(
    fontFamily: displayFamily,
    fontWeight: FontWeight.w500,
    fontSize: 26,
    height: 32 / 26,
    color: ink,
  );

  static const TextStyle story = TextStyle(
    fontFamily: storyFamily,
    fontWeight: FontWeight.w400,
    fontSize: 19,
    height: 32 / 19,
    color: text,
  );

  static const TextStyle ui = TextStyle(
    fontFamily: uiFamily,
    fontWeight: FontWeight.w400,
    fontSize: 16,
    height: 24 / 16,
    color: text,
  );

  static const TextStyle uiSecondary = TextStyle(
    fontFamily: uiFamily,
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 20 / 14,
    color: secondary,
  );

  static const TextStyle kicker = TextStyle(
    fontFamily: uiFamily,
    fontWeight: FontWeight.w600,
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.8,
    color: sepia,
  );

  /// Estilo base para botones `OutlinedButton` en color tinta.
  /// Para añadir `shape` específico usa `.copyWith(shape: ...)`.
  static ButtonStyle get navyOutlinedButton => OutlinedButton.styleFrom(
        foregroundColor: ink,
        side: const BorderSide(color: ink),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  static ThemeData get light {
    final base = ThemeData.light(useMaterial3: true);
    final radiusShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    return base.copyWith(
      scaffoldBackgroundColor: cream,
      colorScheme: const ColorScheme.light(
        primary: ink,
        onPrimary: Colors.white,
        secondary: ink,
        onSecondary: Colors.white,
        surface: cream,
        onSurface: text,
        surfaceContainerHighest: Color(0xFFEDEDD4),
        outline: divider,
        error: error,
        onError: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: cream,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: divider,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: displayFamily,
          color: ink,
          fontSize: 22,
          fontWeight: FontWeight.w500,
          height: 28 / 22,
        ),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontFamily: displayFamily,
          fontSize: 57,
          height: 64 / 57,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        displayMedium: TextStyle(
          fontFamily: displayFamily,
          fontSize: 45,
          height: 52 / 45,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        displaySmall: TextStyle(
          fontFamily: displayFamily,
          fontSize: 36,
          height: 44 / 36,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        headlineLarge: screenTitle,
        headlineMedium: TextStyle(
          fontFamily: displayFamily,
          fontSize: 28,
          height: 36 / 28,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        headlineSmall: milestoneTitle,
        titleLarge: TextStyle(
          fontFamily: displayFamily,
          fontSize: 22,
          height: 28 / 22,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        titleMedium: TextStyle(
          fontFamily: uiFamily,
          fontSize: 16,
          height: 24 / 16,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        titleSmall: TextStyle(
          fontFamily: uiFamily,
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        bodyLarge: ui,
        bodyMedium: uiSecondary,
        bodySmall: TextStyle(
          fontFamily: uiFamily,
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w400,
          color: secondary,
        ),
        labelLarge: TextStyle(
          fontFamily: uiFamily,
          fontSize: 16,
          height: 24 / 16,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        labelMedium: TextStyle(
          fontFamily: uiFamily,
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          color: secondary,
        ),
        labelSmall: kicker,
      ),
      dividerTheme: const DividerThemeData(color: divider, thickness: 1),
      cardTheme: const CardThemeData(
        color: paper,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
          side: BorderSide(color: divider),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: ink),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(
            fontFamily: uiFamily,
            fontSize: 16,
            height: 24 / 16,
            fontWeight: FontWeight.w600,
          ),
          shape: radiusShape,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: ink),
          shape: radiusShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          textStyle: const TextStyle(
            fontFamily: uiFamily,
            fontSize: 16,
            height: 24 / 16,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        hintStyle: uiSecondary,
        labelStyle: uiSecondary,
        border: UnderlineInputBorder(
          borderSide: const BorderSide(color: divider),
        ),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: divider),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: ink, width: 1.5),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: paper,
        modalBackgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusSheet),
          ),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        titleTextStyle: TextStyle(
          fontFamily: displayFamily,
          color: ink,
          fontSize: 22,
          fontWeight: FontWeight.w500,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cream,
        indicatorColor: ink.withValues(alpha: 0.14),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: uiFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? ink : secondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? ink : secondary,
            size: 24,
          );
        }),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: TextStyle(
          fontFamily: uiFamily,
          fontSize: 14,
          height: 20 / 14,
          color: Colors.white,
        ),
      ),
    );
  }
}
