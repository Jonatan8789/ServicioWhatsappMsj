import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../shared/data_explorer.dart';
import '../../theme/oqua_colors.dart';

class _CambioPrecio {
  final String productoNombre;
  final String tipo;
  final double precioCostoAnterior;
  final double precioCostoNuevo;
  final double precioVentaAnterior;
  final double precioVentaNuevo;
  final String? usuario;
  final DateTime fecha;

  _CambioPrecio({
    required this.productoNombre,
    required this.tipo,
    required this.precioCostoAnterior,
    required this.precioCostoNuevo,
    required this.precioVentaAnterior,
    required this.precioVentaNuevo,
    required this.fecha,
    this.usuario,
  });

  factory _CambioPrecio.fromFirestore(Map<String, dynamic> data) {
    return _CambioPrecio(
      productoNombre: data['productoNombre']?.toString() ?? '?',
      tipo: data['tipo']?.toString() ?? '?',
      precioCostoAnterior:
          (data['precioCostoAnterior'] as num?)?.toDouble() ?? 0.0,
      precioCostoNuevo: (data['precioCostoNuevo'] as num?)?.toDouble() ?? 0.0,
      precioVentaAnterior:
          (data['precioVentaAnterior'] as num?)?.toDouble() ?? 0.0,
      precioVentaNuevo: (data['precioVentaNuevo'] as num?)?.toDouble() ?? 0.0,
      usuario: data['usuario']?.toString(),
      fecha: (data['fecha'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// Explorador de historial de precios — registra cada cambio de Costo de
/// Reposición y PVP de un artículo de Inventario Central, tanto por edición
/// manual como por Ajuste Masivo %. Lee de 'historial_precios'.
class ExploradorHistorialPreciosPage extends StatelessWidget {
  const ExploradorHistorialPreciosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(title: const Text('Historial de Precios')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('historial_precios')
              .orderBy('fecha', descending: true)
              .limit(2000)
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final cambios = snapshot.data!.docs
                .map(
                  (d) => _CambioPrecio.fromFirestore(
                    d.data() as Map<String, dynamic>,
                  ),
                )
                .toList();

            if (cambios.isEmpty) {
              return const Center(
                child: Text(
                  'Todavía no hay cambios de precio registrados.\n'
                  'Van a empezar a aparecer con la próxima edición o Ajuste Masivo de Inventario Central.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: OquaColors.textSecondary),
                ),
              );
            }

            String fmtVar(double anterior, double nuevo) {
              final signo = nuevo >= anterior ? '+' : '';
              final variacion = anterior != 0
                  ? ((nuevo - anterior) / anterior) * 100
                  : 0.0;
              return '\$${anterior.toStringAsFixed(0)} → \$${nuevo.toStringAsFixed(0)} ($signo${variacion.toStringAsFixed(1)}%)';
            }

            return DataExplorer<_CambioPrecio>(
              items: cambios,
              nombreArchivoCsv: 'historial_precios',
              fechaDe: (c) => c.fecha,
              columnas: [
                ColumnaExplorador(
                  etiqueta: 'Fecha',
                  texto: (c) => DateFormat('dd/MM/yyyy HH:mm').format(c.fecha),
                  orden: (c) => c.fecha,
                ),
                ColumnaExplorador(
                  etiqueta: 'Producto',
                  texto: (c) => c.productoNombre,
                ),
                ColumnaExplorador(etiqueta: 'Tipo', texto: (c) => c.tipo),
                ColumnaExplorador(
                  etiqueta: 'Costo de Reposición',
                  texto: (c) =>
                      fmtVar(c.precioCostoAnterior, c.precioCostoNuevo),
                ),
                ColumnaExplorador(
                  etiqueta: 'Precio de Venta (PVP)',
                  texto: (c) =>
                      fmtVar(c.precioVentaAnterior, c.precioVentaNuevo),
                ),
                ColumnaExplorador(
                  etiqueta: 'Usuario',
                  texto: (c) => c.usuario ?? '-',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
