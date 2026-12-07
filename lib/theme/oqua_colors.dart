import 'package:flutter/material.dart';

/// Paleta oficial de marca de OQUA Club Deportivo.
///
/// Reemplaza gradualmente a `AppColors` (app_theme.dart) pantalla por
/// pantalla — mientras dura la migración, ambos sistemas conviven: lo que
/// todavía no se tocó sigue usando `AppColors`/`AppTheme`, y lo rediseñado
/// usa `OquaColors`/`OquaTheme`.
class OquaColors {
  OquaColors._();

  /// Identidad principal — sidebar oscuro, encabezados de alto contraste.
  static const Color petrol = Color(0xFF023B43);

  /// Gradientes de botones e interacciones principales.
  static const Color deepTeal = Color(0xFF065A66);

  /// Destacados, indicadores activos, íconos y gráficos.
  static const Color aqua = Color(0xFF00A8B5);

  /// Fondos de píldoras/badges, hovers suaves en filas de tablas.
  static const Color mint = Color(0xFFE0F4F5);

  /// Fondo de pantalla general.
  static const Color background = Color(0xFFF4F8F9);

  /// Superficies / tarjetas.
  static const Color surface = Color(0xFFFFFFFF);

  /// Paneles "muted" (resúmenes, inputs agrupados) — un tono gris neutro
  /// distinto del `background` general. Equivalente directo de
  /// `AppColors.surfaceMuted` (sistema legacy) para pantallas migradas.
  static const Color surfaceMuted = Color(0xFFF1F5F9);

  /// Borde sutil para tarjetas/superficies: `petrol` al 8% de opacidad.
  static Color get surfaceBorder => petrol.withValues(alpha: 0.08);

  static const Color textPrimary = Color(0xFF0A2226);
  static const Color textSecondary = Color(0xFF5A7478);

  /// Tercer nivel de texto (placeholders, metadatos de baja prioridad) —
  /// equivalente directo de `AppColors.textMuted`.
  static const Color textMuted = Color(0xFF94A3B8);

  // Semántico (independiente del acento de marca) — mismos valores que
  // AppColors para no introducir un segundo criterio de "qué es verde/rojo".
  static const Color success = Color(0xFF16A34A);
  static const Color successSoft = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFFF7ED);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerSoft = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF2563EB);
  static const Color infoSoft = Color(0xFFEFF6FF);

  /// Gradiente principal para botones primarios y fondos de marca (login,
  /// encabezados).
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [petrol, deepTeal],
  );

  /// Sombra tintada con el color de marca en vez de gris puro — se usa en
  /// tarjetas y botones (ver OquaCard/OquaButton).
  static List<BoxShadow> cardShadow({double opacity = 0.08}) => [
    BoxShadow(
      color: petrol.withValues(alpha: opacity),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
}

/// Radios y espaciados consistentes (mismos valores que AppRadius/AppSpacing
/// — no hace falta un segundo criterio numérico, sólo la paleta cambia).
class OquaRadius {
  OquaRadius._();
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

class OquaSpacing {
  OquaSpacing._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}
