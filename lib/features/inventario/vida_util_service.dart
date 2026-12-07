import 'package:cloud_firestore/cloud_firestore.dart';

/// Vida útil de un insumo: cuántos días pasan, en promedio, entre una
/// compra y la siguiente. Se calcula únicamente con movimientos
/// `tipo: 'Compra'` (ver `MovimientoStockService.registrarCompra`) — los
/// ajustes manuales de stock no cuentan, porque mezclan reposiciones con
/// correcciones por rotura/conteo y no son un dato confiable de consumo.
class VidaUtilInsumo {
  final String productoId;
  final String productoNombre;
  final DateTime? ultimaCompra;
  final int? ultimaCompraCantidad;
  final double? vidaUtilPromedioDias;
  final DateTime? proximaCompraProyectada;
  final int cantidadComprasRegistradas;

  const VidaUtilInsumo({
    required this.productoId,
    required this.productoNombre,
    this.ultimaCompra,
    this.ultimaCompraCantidad,
    this.vidaUtilPromedioDias,
    this.proximaCompraProyectada,
    required this.cantidadComprasRegistradas,
  });

  bool get tieneDatosSuficientes => vidaUtilPromedioDias != null;
}

class VidaUtilService {
  VidaUtilService._();

  static Future<VidaUtilInsumo> calcularVidaUtil({
    required String productoId,
    required String productoNombre,
  }) async {
    final query = await FirebaseFirestore.instance
        .collection('movimientos_stock')
        .where('productoId', isEqualTo: productoId)
        .where('tipo', isEqualTo: 'Compra')
        .orderBy('fecha')
        .get();

    final compras = query.docs
        .map((d) => d.data())
        .where((d) => d['fecha'] is Timestamp)
        .toList();

    if (compras.isEmpty) {
      return VidaUtilInsumo(
        productoId: productoId,
        productoNombre: productoNombre,
        cantidadComprasRegistradas: 0,
      );
    }

    final fechas = compras
        .map((d) => (d['fecha'] as Timestamp).toDate())
        .toList();
    final DateTime ultimaCompra = fechas.last;
    final int? ultimaCompraCantidad = (compras.last['cantidad'] as num?)
        ?.toInt();

    if (fechas.length < 2) {
      return VidaUtilInsumo(
        productoId: productoId,
        productoNombre: productoNombre,
        ultimaCompra: ultimaCompra,
        ultimaCompraCantidad: ultimaCompraCantidad,
        cantidadComprasRegistradas: fechas.length,
      );
    }

    final List<int> intervalosDias = [];
    for (var i = 1; i < fechas.length; i++) {
      intervalosDias.add(fechas[i].difference(fechas[i - 1]).inDays);
    }
    final double promedioDias =
        intervalosDias.reduce((a, b) => a + b) / intervalosDias.length;

    return VidaUtilInsumo(
      productoId: productoId,
      productoNombre: productoNombre,
      ultimaCompra: ultimaCompra,
      ultimaCompraCantidad: ultimaCompraCantidad,
      vidaUtilPromedioDias: promedioDias,
      proximaCompraProyectada: ultimaCompra.add(
        Duration(days: promedioDias.round()),
      ),
      cantidadComprasRegistradas: fechas.length,
    );
  }
}
