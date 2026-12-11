import 'package:cloud_firestore/cloud_firestore.dart';

/// Ocurrencia materializada de un [CronogramaModel] para una fecha concreta
/// (ver functions/index.js, `_generarOcurrenciasDeUnCronograma`). El titular
/// (idProfesor/nombreProfesor) nunca se sobreescribe al cargar una
/// suplencia puntual — se preserva como historial.
class ClaseCronogramaModel {
  final String id;
  final String cronogramaId;
  final String idProfesor;
  final String nombreProfesor;
  final String deporte;
  final String idBloqueHorario;
  final DateTime fecha;
  final String estadoClase; // 'Programada' | 'Cancelada'
  final String? profesorSuplenteId;
  final String? profesorSuplenteNombre;
  final String? motivoSuplencia;

  ClaseCronogramaModel({
    required this.id,
    required this.cronogramaId,
    required this.idProfesor,
    required this.nombreProfesor,
    required this.deporte,
    required this.idBloqueHorario,
    required this.fecha,
    this.estadoClase = 'Programada',
    this.profesorSuplenteId,
    this.profesorSuplenteNombre,
    this.motivoSuplencia,
  });

  String get profesorDelDiaId => profesorSuplenteId ?? idProfesor;
  String get profesorDelDiaNombre => profesorSuplenteNombre ?? nombreProfesor;
  bool get tieneSuplente =>
      profesorSuplenteId != null && profesorSuplenteId!.isNotEmpty;

  factory ClaseCronogramaModel.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    return ClaseCronogramaModel(
      id: id,
      cronogramaId: data['cronogramaId']?.toString() ?? '',
      idProfesor: data['idProfesor']?.toString() ?? '',
      nombreProfesor: data['nombreProfesor']?.toString() ?? '',
      deporte: data['deporte']?.toString() ?? '',
      idBloqueHorario: data['idBloqueHorario']?.toString() ?? '',
      fecha: (data['fecha'] as Timestamp?)?.toDate() ?? DateTime.now(),
      estadoClase: data['estadoClase']?.toString() ?? 'Programada',
      profesorSuplenteId: data['profesorSuplenteId']?.toString(),
      profesorSuplenteNombre: data['profesorSuplenteNombre']?.toString(),
      motivoSuplencia: data['motivoSuplencia']?.toString(),
    );
  }
}
