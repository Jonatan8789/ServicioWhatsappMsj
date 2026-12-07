import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'oqua_colors.dart';

/// Tema Material 3 de OQUA Club Deportivo: tipografía de marca (Plus Jakarta
/// Sans para títulos, Inter para texto/tablas/formularios), tarjetas con
/// sombra tintada en vez de gris duro, e inputs/botones redondeados.
class OquaTheme {
  OquaTheme._();

  static ThemeData get staff {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: OquaColors.petrol,
        primary: OquaColors.petrol,
        secondary: OquaColors.aqua,
        surface: OquaColors.surface,
        error: OquaColors.danger,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: OquaColors.background,
    );

    final displayFont = GoogleFonts.plusJakartaSansTextTheme();
    final bodyFont = GoogleFonts.interTextTheme();

    return base.copyWith(
      textTheme: bodyFont
          .apply(
            bodyColor: OquaColors.textPrimary,
            displayColor: OquaColors.textPrimary,
          )
          .copyWith(
            displayLarge: displayFont.displayLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: OquaColors.textPrimary,
            ),
            headlineMedium: displayFont.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: OquaColors.textPrimary,
              letterSpacing: -0.2,
            ),
            headlineSmall: displayFont.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: OquaColors.textPrimary,
              letterSpacing: -0.2,
            ),
            titleLarge: displayFont.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: OquaColors.textPrimary,
            ),
            titleMedium: displayFont.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: OquaColors.textPrimary,
            ),
            bodyMedium: bodyFont.bodyMedium?.copyWith(
              color: OquaColors.textPrimary,
            ),
            bodySmall: bodyFont.bodySmall?.copyWith(
              color: OquaColors.textSecondary,
            ),
            labelSmall: bodyFont.labelSmall?.copyWith(
              color: OquaColors.textSecondary,
              letterSpacing: 0.4,
            ),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: OquaColors.petrol,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: displayFont.titleLarge?.copyWith(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: OquaColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OquaRadius.lg),
          side: BorderSide(color: OquaColors.surfaceBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: OquaColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: OquaSpacing.md,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OquaRadius.md),
          borderSide: BorderSide(color: OquaColors.surfaceBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OquaRadius.md),
          borderSide: BorderSide(color: OquaColors.surfaceBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OquaRadius.md),
          borderSide: const BorderSide(color: OquaColors.aqua, width: 1.8),
        ),
        labelStyle: const TextStyle(color: OquaColors.textSecondary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: OquaColors.petrol,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: OquaSpacing.md,
            vertical: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(OquaRadius.md),
          ),
        ).copyWith(
          mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: OquaColors.petrol,
          side: BorderSide(color: OquaColors.surfaceBorder),
          padding: const EdgeInsets.symmetric(
            horizontal: OquaSpacing.md,
            vertical: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(OquaRadius.md),
          ),
        ).copyWith(
          mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: OquaColors.petrol,
        ).copyWith(
          mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: OquaColors.mint,
        labelStyle: const TextStyle(
          color: OquaColors.petrol,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OquaRadius.pill),
          side: BorderSide(color: OquaColors.surfaceBorder),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: OquaColors.surfaceBorder,
        thickness: 1,
        space: 24,
      ),
    );
  }
}
