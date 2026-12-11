import 'package:cloud_firestore/cloud_firestore.dart';
import 'evento_calendario_model.dart';

/// Escrituras del Calendario sobre 'clases_padel'/'clases_cronograma'
/// (suplencia puntual, cancelar/reactivar) y 'eventos_calendario' (CRUD
/// libre). Ambas colecciones de clases comparten los mismos 3 campos de
/// suplencia (`profesorSuplenteId`, `profesorSuplenteNombre`,
/// `motivoSuplencia`) y el mismo `estadoClase`, por eso un solo método sirve
/// para las dos (parámetro `coleccion`).
class CalendarioRepository {
  final FirebaseFirestore _db;

  CalendarioRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  Future<void> marcarSuplente(
    String coleccion,
    String docId, {
    required String suplenteId,
    required String suplenteNombre,
    String? motivo,
  }) {
    return _db.collection(coleccion).doc(docId).update({
      'profesorSuplenteId': suplenteId,
      'profesorSuplenteNombre': suplenteNombre,
      'motivoSuplencia': motivo,
    });
  }

  Future<void> revertirSuplente(String coleccion, String docId) {
    return _db.collection(coleccion).doc(docId).update({
      'profesorSuplenteId': null,
      'profesorSuplenteNombre': null,
      'motivoSuplencia': null,
    });
  }

  Future<void> marcarCancelada(String coleccion, String docId) {
    return _db.collection(coleccion).doc(docId).update({
      'estadoClase': 'Cancelada',
    });
  }

  Future<void> reactivar(String coleccion, String docId) {
    return _db.collection(coleccion).doc(docId).update({
      'estadoClase': 'Programada',
    });
  }

  Future<void> crearEvento(EventoCalendarioModel evento) {
    return _db.collection('eventos_calendario').add(evento.toFirestore());
  }

  Future<void> eliminarEvento(String id) {
    return _db.collection('eventos_calendario').doc(id).delete();
  }
}
