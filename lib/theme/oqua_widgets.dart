import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'oqua_colors.dart';

/// Botón primario de marca: gradiente `petrol -> deepTeal` (o `aqua` sólido
/// para variante de acento), cursor de mano y una leve elevación/realce al
/// pasar el mouse — reemplaza el `ElevatedButton` a mano que se repetía con
/// pequeñas variaciones en cada pantalla.
class OquaButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool outlined;
  final bool expand;
  final Color? accentColor;

  const OquaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.outlined = false,
    this.expand = true,
    this.accentColor,
  });

  @override
  State<OquaButton> createState() => _OquaButtonState();
}

class _OquaButtonState extends State<OquaButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bool disabled = widget.onPressed == null || widget.loading;
    final Color accent = widget.accentColor ?? OquaColors.petrol;

    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: widget.outlined ? accent : Colors.white,
            ),
          )
        else ...[
          if (widget.icon != null) ...[
            Icon(
              widget.icon,
              size: 18,
              color: widget.outlined ? accent : Colors.white,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: widget.outlined ? accent : Colors.white,
            ),
          ),
        ],
      ],
    );

    final decoration = widget.outlined
        ? BoxDecoration(
            // Tiñe con el propio color de acento (no un mint fijo): así un
            // OquaButton outlined en blanco sobre un fondo oscuro (ej. el
            // panel de "Accesos de Caja Rápidos") también se ve bien en
            // hover, sin perder contraste de texto.
            color: _hover ? accent.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(OquaRadius.md),
            border: Border.all(color: accent),
          )
        : BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [accent, OquaColors.deepTeal],
            ),
            borderRadius: BorderRadius.circular(OquaRadius.md),
            boxShadow: _hover && !disabled
                ? OquaColors.cardShadow(opacity: 0.28)
                : OquaColors.cardShadow(opacity: 0.14),
          );

    return MouseRegion(
      cursor: disabled
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(
          0,
          _hover && !disabled ? -2 : 0,
          0,
        ),
        width: widget.expand ? double.infinity : null,
        height: 52,
        decoration: disabled
            ? decoration.copyWith(
                gradient: widget.outlined ? null : null,
                color: widget.outlined
                    ? Colors.transparent
                    : OquaColors.textSecondary.withValues(alpha: 0.35),
                boxShadow: const [],
              )
            : decoration,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(OquaRadius.md),
            onTap: disabled ? null : widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta base: bordes redondeados, borde sutil tintado con el color de
/// marca y sombra difuminada en vez de sombra gris dura — reemplaza el
/// `Container` + `BoxDecoration` a mano que se repetía por pantalla.
class OquaCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const OquaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OquaSpacing.lg),
    this.radius = OquaRadius.lg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: OquaColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: OquaColors.surfaceBorder),
        boxShadow: OquaColors.cardShadow(),
      ),
      child: child,
    );
  }
}

/// Tarjeta de métrica (ícono + número grande + etiqueta, con tendencia
/// opcional) — equivalente de marca a `MetricCard` (app_theme.dart) para
/// pantallas ya migradas a OquaColors.
class OquaMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? trend;
  final bool trendUp;

  const OquaMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent = OquaColors.aqua,
    this.trend,
    this.trendUp = true,
  });

  @override
  Widget build(BuildContext context) {
    return OquaCard(
      padding: const EdgeInsets.all(OquaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(OquaRadius.sm),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              if (trend != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (trendUp ? OquaColors.success : OquaColors.danger)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(OquaRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        trendUp
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 12,
                        color: trendUp ? OquaColors.success : OquaColors.danger,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        trend!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: trendUp
                              ? OquaColors.success
                              : OquaColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: OquaSpacing.md),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: OquaColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: OquaColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta con efecto vidrio (glassmorphism) — para usar sobre fondos
/// oscuros/con imagen (login, barras flotantes), nunca sobre el fondo claro
/// general (ahí alcanza con OquaCard).
class OquaGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const OquaGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OquaSpacing.xl),
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Píldora de estado (socio al día, nivel, cuota vencida, etc.) con los
/// colores de marca — reemplaza los Container+BoxDecoration repetidos a
/// mano. Para estados semánticos (éxito/alerta/error) pasá `color`
/// explícito (OquaColors.success, .warning, .danger); el default usa el
/// acento mint/petrol de marca.
class OquaBadge extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;

  const OquaBadge({super.key, required this.label, this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final c = color ?? OquaColors.petrol;
    final bg = color == null ? OquaColors.mint : color!.withValues(alpha: 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(OquaRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: c),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reemplazo de `AlertDialog` con identidad OQUA: mismo contrato (title /
/// content / actions), pensado para migrar cada diálogo cambiando solo el
/// nombre del widget. Soluciona el problema real de los diálogos viejos —
/// con el ancho angosto que trae `AlertDialog` por defecto, dos campos en
/// una `Row` (ej. "Cupo máximo" / "Precio por alumno") truncan su label —
/// dándoles un ancho generoso y a la vez responsivo en pantallas chicas.
class OquaDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final double maxWidth;

  const OquaDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.maxWidth = 460,
  });

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final width = math.min(maxWidth, screenSize.width - 48);

    return Dialog(
      backgroundColor: OquaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OquaRadius.lg),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: width,
          maxHeight: screenSize.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                DefaultTextStyle(
                  style: Theme.of(context).textTheme.titleLarge!,
                  child: title!,
                ),
              if (title != null && content != null)
                const SizedBox(height: OquaSpacing.md),
              if (content != null) Flexible(child: content!),
              if (actions != null && actions!.isNotEmpty) ...[
                const SizedBox(height: OquaSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (int i = 0; i < actions!.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      actions![i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Dibuja 2-3 capas de ondas superpuestas (distinta opacidad/desfasaje) que
/// evocan la ola del isotipo OQUA — pensado como fondo de pantallas de
/// marca (login, encabezados). Se anima solo si se envuelve en un
/// `AnimatedBuilder`/`TweenAnimationBuilder` externo pasando `phase`.
class OquaWavePainter extends CustomPainter {
  final double phase;
  final List<Color> colors;

  const OquaWavePainter({this.phase = 0, this.colors = const []});

  @override
  void paint(Canvas canvas, Size size) {
    // 🚨 Durante un primer layout transitorio el tamaño puede llegar en 0
    // (antes de que las constraints reales se propaguen) — con size.width
    // en 0, waveLength da 0 y el seno de x/0 produce NaN, que corrompe el
    // Path entero (Skia/CanvasKit no pinta nada más en ese frame). No tiene
    // sentido pintar ondas en un lienzo sin área de todos modos.
    if (size.width <= 0 || size.height <= 0) return;

    final palette = colors.isNotEmpty
        ? colors
        : [
            Colors.white.withValues(alpha: 0.06),
            OquaColors.aqua.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0.04),
          ];

    for (var i = 0; i < palette.length; i++) {
      final path = Path();
      final baseHeight = size.height * (0.72 + i * 0.07);
      final amplitude = 18.0 + i * 10;
      final waveLength = size.width / (1.1 + i * 0.3);
      final shift = phase * (18 + i * 8) + i * 40;

      path.moveTo(0, baseHeight);
      for (double x = 0; x <= size.width; x += 8) {
        final y =
            baseHeight +
            amplitude * math.sin((x + shift) / waveLength);
        path.lineTo(x, y);
      }
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
      path.close();

      canvas.drawPath(path, Paint()..color = palette[i]);
    }
  }

  @override
  bool shouldRepaint(covariant OquaWavePainter oldDelegate) =>
      oldDelegate.phase != phase;
}
