import 'package:cloud_firestore/cloud_firestore.dart';

/// Cliente no-socio: alguien que alquila cancha de pádel, compra en el
/// buffet, etc. sin ser miembro del club. A diferencia de SocioModel no
/// tiene cuota, cuenta corriente ni asignaciones deportivas — es sólo un
/// padrón liviano para poder buscarlo y vincularlo en vez de tipear un
/// nombre suelto cada vez (reservas de cancha, buscador del POS).
class ClienteModel {
  final String id;
  final String nombre;
  final String dni;
  final String telefono;
  final String? email;
  final String? notas;
  final DateTime? fechaAlta;
  // 💳 Cuenta corriente propia (igual que socios) — negativo = deuda,
  // positivo = saldo a favor. Se usa cuando se alquila cancha o se compra
  // en el buffet "a cuenta" en vez de pagar en el momento.
  final double saldoCuentaCorriente;

  ClienteModel({
    required this.id,
    required this.nombre,
    required this.dni,
    required this.telefono,
    this.email,
    this.notas,
    this.fechaAlta,
    this.saldoCuentaCorriente = 0.0,
  });

  factory ClienteModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ClienteModel(
      id: doc.id,
      nombre: data['nombre'] ?? '',
      dni: data['dni'] ?? '',
      telefono: data['telefono'] ?? '',
      email: data['email'],
      notas: data['notas'],
      fechaAlta: (data['fechaAlta'] as Timestamp?)?.toDate(),
      saldoCuentaCorriente:
          (data['saldoCuentaCorriente'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'nombre': nombre,
      'dni': dni,
      'telefono': telefono,
      'email': email,
      'notas': notas,
      'fechaAlta': fechaAlta != null
          ? Timestamp.fromDate(fechaAlta!)
          : FieldValue.serverTimestamp(),
      // 🚨 No se incluye 'saldoCuentaCorriente' acá a propósito: este
      // toFirestore() lo usa el formulario de alta/edición del padrón
      // (clientes_page.dart), que nunca debe pisar el saldo real — eso sólo
      // lo tocan los movimientos de cuenta corriente (POS, reservas,
      // RegistrarCobroClienteDialog) vía FieldValue.increment.
    };
  }
}
