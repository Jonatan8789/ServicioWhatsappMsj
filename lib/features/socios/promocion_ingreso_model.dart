import 'package:cloud_firestore/cloud_firestore.dart';

/// Promociones de ingreso configurables por el admin (ej. "25% + matrícula
/// bonificada para socios nuevos") — se definen una vez en
/// 'promociones_ingreso' y se aplican a un socio puntual al darlo de alta
/// (ver alta_socio_page.dart). [duracionMeses] es relativo a la fecha de
/// alta DE CADA socio (no una fecha de corte fija de la promo en sí); null
/// significa "sin vencimiento, hasta que un admin lo quite a mano".
class PromocionIngresoModel {
  final String id;
  final String nombre;
  final double descuentoPorcentaje;
  final int? duracionMeses;
  final bool matriculaBonificada;
  final bool activa;

  const PromocionIngresoModel({
    required this.id,
    required this.nombre,
    required this.descuentoPorcentaje,
    required this.duracionMeses,
    required this.matriculaBonificada,
    required this.activa,
  });

  factory PromocionIngresoModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    return PromocionIngresoModel(
      id: doc.id,
      nombre: data['nombre']?.toString() ?? '',
      descuentoPorcentaje: (data['descuentoPorcentaje'] as num?)?.toDouble() ?? 0.0,
      duracionMeses: (data['duracionMeses'] as num?)?.toInt(),
      matriculaBonificada: data['matriculaBonificada'] == true,
      activa: data['activa'] == true,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'nombre': nombre,
        'descuentoPorcentaje': descuentoPorcentaje,
        'duracionMeses': duracionMeses,
        'matriculaBonificada': matriculaBonificada,
        'activa': activa,
      };
}

/// Dado el período ("YYYY-MM") de alta de un socio y la duración en meses
/// de la promo, calcula hasta qué período inclusive sigue vigente el
/// descuento. Devuelve null (sin vencimiento) si [duracionMeses] es null.
String? calcularDescuentoIngresoHasta({
  required DateTime fechaAlta,
  required int? duracionMeses,
}) {
  if (duracionMeses == null) return null;
  final fechaHasta = DateTime(fechaAlta.year, fechaAlta.month + duracionMeses - 1, 1);
  return '${fechaHasta.year}-${fechaHasta.month.toString().padLeft(2, '0')}';
}
