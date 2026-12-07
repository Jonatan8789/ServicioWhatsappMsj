import 'package:uuid/uuid.dart';

/// Un día + bloque horario dentro de una [AsignacionDeportivaModel]. Un mismo
/// deporte puede tener varias entradas (ej: Pádel lunes 19-20hs Y miércoles
/// 20-21hs).
class HorarioAsignacion {
  final String dia;
  final String idBloqueHorario;

  const HorarioAsignacion({required this.dia, required this.idBloqueHorario});

  Map<String, dynamic> toMap() {
    return {'dia': dia, 'idBloqueHorario': idBloqueHorario};
  }

  factory HorarioAsignacion.fromMap(Map<String, dynamic> map) {
    return HorarioAsignacion(
      dia: map['dia']?.toString() ?? '',
      idBloqueHorario: map['idBloqueHorario']?.toString() ?? '',
    );
  }
}

/// Una práctica deportiva de un socio: su deporte, frecuencia semanal (de la
/// que depende la tarifa y el límite de clases de ESE deporte) y uno o más
/// (día, horario). Un socio puede tener varias asignaciones simultáneas
/// (multi-deporte), cada una facturando y acreditando clases de forma
/// independiente.
class AsignacionDeportivaModel {
  final String id;
  final String deporte;
  final String frecuencia;
  final List<HorarioAsignacion> horarios;
  final bool activo;

  AsignacionDeportivaModel({
    String? id,
    required this.deporte,
    required this.frecuencia,
    this.horarios = const [],
    this.activo = true,
  }) : id = id ?? const Uuid().v4();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'deporte': deporte,
      'frecuencia': frecuencia,
      'horarios': horarios.map((h) => h.toMap()).toList(),
      'activo': activo,
    };
  }

  factory AsignacionDeportivaModel.fromMap(Map<String, dynamic> map) {
    return AsignacionDeportivaModel(
      id: map['id']?.toString(),
      deporte: map['deporte']?.toString() ?? '',
      frecuencia: map['frecuencia']?.toString() ?? '',
      horarios: (map['horarios'] as List<dynamic>? ?? [])
          .map((h) => HorarioAsignacion.fromMap(Map<String, dynamic>.from(h)))
          .toList(),
      activo: map['activo'] == null ? true : map['activo'] == true,
    );
  }
}
