import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../theme/oqua_colors.dart';
import 'inventario_general_model.dart';
import 'vida_util_service.dart';

/// Para cada insumo de "Insumos / Mantenimiento": su última compra, la vida
/// útil promedio (días entre una compra y la siguiente) y la próxima
/// compra proyectada — ordenados por la más próxima primero, a modo de
/// lista de prioridad de compra.
///
/// 🚨 Esto sólo cuenta compras registradas con "Registrar compra/reposición"
/// (`MovimientoStockService.registrarCompra`, tipo 'Compra') desde que se
/// agregó esta función — no hay forma confiable de reconstruir compras
/// pasadas a partir de los ajustes manuales de stock existentes, que mezclan
/// reposiciones con correcciones por rotura/conteo. Un insumo recién
/// empezado a registrar necesita al menos 2 compras para mostrar una vida
/// útil.
class VidaUtilMantenimientoPage extends StatefulWidget {
  const VidaUtilMantenimientoPage({super.key});

  @override
  State<VidaUtilMantenimientoPage> createState() =>
      _VidaUtilMantenimientoPageState();
}

class _VidaUtilMantenimientoPageState
    extends State<VidaUtilMantenimientoPage> {
  late Future<List<VidaUtilInsumo>> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = _cargar();
  }

  Future<List<VidaUtilInsumo>> _cargar() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('inventario_general')
        .where('tipoInventario', isEqualTo: tipoInventarioMantenimiento)
        .get();

    final resultados = await Future.wait(
      snapshot.docs.map((doc) {
        final data = doc.data();
        return VidaUtilService.calcularVidaUtil(
          productoId: doc.id,
          productoNombre: (data['nombre'] as String?) ?? '(sin nombre)',
        );
      }),
    );

    // 🥇 Primero los que tienen proyección (más próxima primero), después
    // los que todavía no tienen 2 compras registradas.
    resultados.sort((a, b) {
      if (a.proximaCompraProyectada == null &&
          b.proximaCompraProyectada == null) {
        return a.productoNombre.compareTo(b.productoNombre);
      }
      if (a.proximaCompraProyectada == null) return 1;
      if (b.proximaCompraProyectada == null) return -1;
      return a.proximaCompraProyectada!.compareTo(b.proximaCompraProyectada!);
    });
    return resultados;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(
        title: const Text('Vida Útil — Insumos de Mantenimiento'),
        backgroundColor: OquaColors.petrol,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<List<VidaUtilInsumo>>(
        future: _futuro,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final datos = snapshot.data ?? [];
          if (datos.isEmpty) {
            return const Center(
              child: Text(
                'No hay insumos cargados en "Insumos / Mantenimiento".',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: datos.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) => _tarjetaInsumo(datos[i]),
          );
        },
      ),
    );
  }

  Widget _tarjetaInsumo(VidaUtilInsumo v) {
    final hoy = DateTime.now();
    final int? diasRestantes = v.proximaCompraProyectada
        ?.difference(hoy)
        .inDays;
    final bool urgente = diasRestantes != null && diasRestantes <= 7;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: urgente
            ? OquaColors.dangerSoft
            : OquaColors.infoSoft,
        child: Icon(
          Icons.timelapse_rounded,
          color: urgente ? OquaColors.danger : OquaColors.info,
        ),
      ),
      title: Text(
        v.productoNombre,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(_subtitulo(v)),
      trailing: v.proximaCompraProyectada != null
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Próx. compra',
                  style: TextStyle(
                    fontSize: 11,
                    color: OquaColors.textSecondary,
                  ),
                ),
                Text(
                  v.proximaCompraProyectada!.toString().substring(0, 10),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: urgente ? OquaColors.danger : OquaColors.textPrimary,
                  ),
                ),
              ],
            )
          : null,
    );
  }

  String _subtitulo(VidaUtilInsumo v) {
    if (v.cantidadComprasRegistradas == 0) {
      return 'Sin compras registradas todavía.';
    }
    final ultima = v.ultimaCompra!.toString().substring(0, 10);
    if (!v.tieneDatosSuficientes) {
      return 'Última compra: $ultima — falta otra compra para calcular la vida útil.';
    }
    final dias = v.vidaUtilPromedioDias!.round();
    return 'Última compra: $ultima · Vida útil promedio: ~$dias días '
        '(${v.cantidadComprasRegistradas} compras registradas)';
  }
}
