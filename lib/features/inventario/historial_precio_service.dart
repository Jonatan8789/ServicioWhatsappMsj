import 'package:cloud_firestore/cloud_firestore.dart';

/// Registro histórico de cambios de precio (costo de reposición y PVP) de un
/// ítem de Inventario Central — análogo a MovimientoStockService pero para
/// precio en vez de cantidad. Alimenta tanto la edición manual de un
/// artículo como el Ajuste Masivo por porcentaje.
class HistorialPrecioService {
  HistorialPrecioService._();

  static Future<void> registrarCambio({
    required String productoId,
    required String productoNombre,
    required String tipo, // 'Ajuste Manual' | 'Ajuste Masivo %'
    required double precioCostoAnterior,
    required double precioCostoNuevo,
    required double precioVentaAnterior,
    required double precioVentaNuevo,
    String? usuario,
  }) async {
    if (precioCostoAnterior == precioCostoNuevo &&
        precioVentaAnterior == precioVentaNuevo) {
      return;
    }
    await FirebaseFirestore.instance.collection('historial_precios').add({
      'productoId': productoId,
      'productoNombre': productoNombre,
      'tipo': tipo,
      'precioCostoAnterior': precioCostoAnterior,
      'precioCostoNuevo': precioCostoNuevo,
      'precioVentaAnterior': precioVentaAnterior,
      'precioVentaNuevo': precioVentaNuevo,
      'usuario': usuario,
      'fecha': FieldValue.serverTimestamp(),
    });
  }

  /// Variante para usar DENTRO de un WriteBatch ya existente (Ajuste
  /// Masivo), para que cada registro de historial quede atómico junto con
  /// la actualización de precio del artículo.
  static void registrarCambioEnBatch(
    WriteBatch batch, {
    required String productoId,
    required String productoNombre,
    required String tipo,
    required double precioCostoAnterior,
    required double precioCostoNuevo,
    required double precioVentaAnterior,
    required double precioVentaNuevo,
    String? usuario,
  }) {
    if (precioCostoAnterior == precioCostoNuevo &&
        precioVentaAnterior == precioVentaNuevo) {
      return;
    }
    final ref = FirebaseFirestore.instance
        .collection('historial_precios')
        .doc();
    batch.set(ref, {
      'productoId': productoId,
      'productoNombre': productoNombre,
      'tipo': tipo,
      'precioCostoAnterior': precioCostoAnterior,
      'precioCostoNuevo': precioCostoNuevo,
      'precioVentaAnterior': precioVentaAnterior,
      'precioVentaNuevo': precioVentaNuevo,
      'usuario': usuario,
      'fecha': FieldValue.serverTimestamp(),
    });
  }
}
