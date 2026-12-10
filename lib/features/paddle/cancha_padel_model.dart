/// Configuración de una cancha de pádel en particular (`canchas_padel`).
///
/// Antes sólo existía `configuracion_paddle/canchas` (una lista plana de
/// nombres) y un único doc de precios globales
/// (`configuraciones_paddle/ajustes_globales`) — todas las canchas cobraban
/// exactamente lo mismo. Acá cada cancha puede pisar el precio/horario de
/// luz global si hace falta (ej. la cancha con muro vale distinto que las de
/// cristal); si un campo queda en null, se usa el valor global como
/// fallback.
/// Clave de segmento de duración usada en `preciosPorDuracion`
/// ('1.0', '1.5', '2.0', '3.0').
String claveSegmentoDuracion(double duracion) => duracion.toStringAsFixed(1);

class CanchaPadelModel {
  final String id;
  final String nombre;
  final String tipoSuperficie;
  final bool activa;
  final bool permiteTurnosFijos;
  // 🎾 Tarifa por segmento de duración (reemplaza el viejo precio lineal por
  // hora): {'1.0': {'socio': x, 'externo': y}, '1.5': {...}, '2.0': {...},
  // '3.0': {...}}. Si una cancha no tiene cargado un segmento, se usa el
  // valor de referencia global (ver configuraciones_paddle/ajustes_globales).
  final Map<String, Map<String, double>> preciosPorDuracion;
  final double? precioAdicionalLuz;
  final int? horaInicioLuz;
  final int ordenVisualizacion;

  const CanchaPadelModel({
    required this.id,
    required this.nombre,
    this.tipoSuperficie = 'Cristal',
    this.activa = true,
    this.permiteTurnosFijos = true,
    this.preciosPorDuracion = const {},
    this.precioAdicionalLuz,
    this.horaInicioLuz,
    this.ordenVisualizacion = 0,
  });

  factory CanchaPadelModel.fromFirestore(String id, Map<String, dynamic> data) {
    final Map<String, Map<String, double>> precios = {};
    final rawPrecios = data['preciosPorDuracion'] as Map<String, dynamic>?;
    if (rawPrecios != null) {
      rawPrecios.forEach((segmento, valores) {
        if (valores is Map) {
          precios[segmento] = {
            'socio': (valores['socio'] as num?)?.toDouble() ?? 0.0,
            'externo': (valores['externo'] as num?)?.toDouble() ?? 0.0,
          };
        }
      });
    }
    return CanchaPadelModel(
      id: id,
      nombre: data['nombre']?.toString() ?? id,
      tipoSuperficie: data['tipoSuperficie']?.toString() ?? 'Cristal',
      activa: data['activa'] as bool? ?? true,
      permiteTurnosFijos: data['permiteTurnosFijos'] as bool? ?? true,
      preciosPorDuracion: precios,
      precioAdicionalLuz: (data['precioAdicionalLuz'] as num?)?.toDouble(),
      horaInicioLuz: (data['horaInicioLuz'] as num?)?.toInt(),
      ordenVisualizacion: (data['ordenVisualizacion'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'nombre': nombre,
      'tipoSuperficie': tipoSuperficie,
      'activa': activa,
      'permiteTurnosFijos': permiteTurnosFijos,
      'preciosPorDuracion': preciosPorDuracion,
      'precioAdicionalLuz': precioAdicionalLuz,
      'horaInicioLuz': horaInicioLuz,
      'ordenVisualizacion': ordenVisualizacion,
    };
  }
}
