import 'package:cloud_firestore/cloud_firestore.dart';

/// Evento especial / reunión suelto de un día concreto (sin recurrencia,
/// sin cupo ni pago) — alta/baja directa desde el Calendario.
class EventoCalendarioModel {
  final String id;
  final String titulo;
  final String descripcion;
  final DateTime fecha;
  final String? horaInicio;
  final String? horaFin;
  final String? profesorId;
  final String? profesorNombre;
  final String creadoPor;

  EventoCalendarioModel({
    required this.id,
    required this.titulo,
    required this.descripcion,
    required this.fecha,
    this.horaInicio,
    this.horaFin,
    this.profesorId,
    this.profesorNombre,
    required this.creadoPor,
  });

  Map<String, dynamic> toFirestore() {
    return {
      'titulo': titulo,
      'descripcion': descripcion,
      'fecha': Timestamp.fromDate(fecha),
      'horaInicio': horaInicio,
      'horaFin': horaFin,
      'profesorId': profesorId,
      'profesorNombre': profesorNombre,
      'creadoPor': creadoPor,
      'creadoEl': FieldValue.serverTimestamp(),
    };
  }

  factory EventoCalendarioModel.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    return EventoCalendarioModel(
      id: id,
      titulo: data['titulo']?.toString() ?? '',
      descripcion: data['descripcion']?.toString() ?? '',
      fecha: (data['fecha'] as Timestamp?)?.toDate() ?? DateTime.now(),
      horaInicio: data['horaInicio']?.toString(),
      horaFin: data['horaFin']?.toString(),
      profesorId: data['profesorId']?.toString(),
      profesorNombre: data['profesorNombre']?.toString(),
      creadoPor: data['creadoPor']?.toString() ?? '',
    );
  }
}
