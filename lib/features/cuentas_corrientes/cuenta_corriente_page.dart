import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/cobro_manual_adelantado_dialog.dart';
import '../../services/registrar_cobro_cliente_dialog.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class CuentaCorrienteSocioPage extends StatefulWidget {
  final String socioId;
  final String nombreSocio;
  // 🧾 'socios' (default, sin tocar los call sites existentes) o 'clientes'
  // — misma pantalla de saldo + historial, sólo cambia la colección leída
  // y qué diálogo abre "Registrar Cobro" (un Cliente no tiene cuota
  // mensual, así que usa RegistrarCobroClienteDialog, más simple).
  final String coleccion;

  const CuentaCorrienteSocioPage({
    super.key,
    required this.socioId,
    required this.nombreSocio,
    this.coleccion = 'socios',
  });

  @override
  State<CuentaCorrienteSocioPage> createState() =>
      _CuentaCorrienteSocioPageState();
}

class _CuentaCorrienteSocioPageState extends State<CuentaCorrienteSocioPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String _filtroTipo = 'Todos';
  String _filtroFecha = 'Todo';
  String _busquedaConcepto = '';
  final _busquedaController = TextEditingController();

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  bool _evaluarFiltroFecha(DateTime fechaMov) {
    final ahora = DateTime.now();
    if (_filtroFecha == 'Hoy') {
      return fechaMov.year == ahora.year &&
          fechaMov.month == ahora.month &&
          fechaMov.day == ahora.day;
    } else if (_filtroFecha == '7dias') {
      return ahora.difference(fechaMov).inDays <= 7;
    } else if (_filtroFecha == '30dias') {
      return ahora.difference(fechaMov).inDays <= 30;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(title: Text('Cuenta Corriente: ${widget.nombreSocio}')),
      body: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==========================================
            // 🚨 ENCABEZADO: TOTALIZADOR DE SALDO EN TIEMPO REAL BLINDADO
            // ==========================================
            StreamBuilder<DocumentSnapshot>(
              stream: _firestore
                  .collection(widget.coleccion)
                  .doc(widget.socioId)
                  .snapshots(),
              builder: (context, socioSnapshot) {
                if (socioSnapshot.connectionState == ConnectionState.waiting) {
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 24),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 24,
                    ),
                    decoration: BoxDecoration(
                      color: OquaColors.surface,
                      borderRadius: BorderRadius.circular(OquaRadius.md),
                      border: Border.all(color: OquaColors.surfaceBorder),
                    ),
                    child: const Center(child: CircularProgressIndicator()),
                  );
                }

                if (socioSnapshot.hasError ||
                    !socioSnapshot.hasData ||
                    !socioSnapshot.data!.exists) {
                  return const SizedBox(height: 10);
                }

                final socioData =
                    socioSnapshot.data!.data() as Map<String, dynamic>? ?? {};

                // 🚨 LEE EL CAMPO EXACTO
                final double saldo = (socioData['saldoCuentaCorriente'] ?? 0.0)
                    .toDouble();
                final String dniSocio = (socioData['dni'] ?? '').toString();

                // 🚨 AHORA NEGATIVO ES DEUDA, POSITIVO ES A FAVOR
                final bool tieneDeuda = saldo < 0;
                final bool saldoAFavor = saldo > 0;

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 24),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 24,
                  ),
                  decoration: BoxDecoration(
                    color: tieneDeuda
                        ? OquaColors.dangerSoft
                        : (saldoAFavor
                              ? OquaColors.infoSoft
                              : OquaColors.successSoft),
                    borderRadius: BorderRadius.circular(OquaRadius.md),
                    border: Border.all(
                      color: tieneDeuda
                          ? OquaColors.danger.withValues(alpha: 0.35)
                          : (saldoAFavor
                                ? OquaColors.info.withValues(alpha: 0.35)
                                : OquaColors.success.withValues(alpha: 0.35)),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ESTADO DE CUENTA ACTUAL',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: OquaColors.textSecondary,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tieneDeuda
                                ? 'Saldo Deudor'
                                : (saldoAFavor
                                      ? 'Saldo a Favor'
                                      : 'Cuenta al Día / Sin Deuda'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: tieneDeuda
                                  ? OquaColors.danger
                                  : (saldoAFavor
                                        ? OquaColors.info
                                        : OquaColors.success),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            tieneDeuda
                                ? '\$${saldo.abs().toStringAsFixed(0)}'
                                : (saldoAFavor
                                      ? '+\$${saldo.abs().toStringAsFixed(0)}'
                                      : '\$0'),
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: tieneDeuda
                                  ? OquaColors.danger
                                  : (saldoAFavor
                                        ? OquaColors.info
                                        : OquaColors.success),
                            ),
                          ),
                          const SizedBox(width: 20),
                          OquaButton(
                            label: 'Registrar Cobro',
                            icon: Icons.point_of_sale_rounded,
                            expand: false,
                            onPressed: () async {
                              final registrado = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => widget.coleccion == 'clientes'
                                    ? RegistrarCobroClienteDialog(
                                        clienteId: widget.socioId,
                                        nombreCliente: widget.nombreSocio,
                                        dniCliente: dniSocio,
                                        montoSugerido: saldo < 0
                                            ? saldo.abs()
                                            : 0.0,
                                      )
                                    : CobroManualAdelantadoDialog(
                                        socioId: widget.socioId,
                                        nombreSocio: widget.nombreSocio,
                                        dniSocio: dniSocio,
                                        montoSugerido: saldo < 0
                                            ? saldo.abs()
                                            : 0.0,
                                      ),
                              );
                              if (registrado == true && mounted) {
                                setState(() {});
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            // ==========================================
            // BARRA DE FILTROS AVANZADA
            // ==========================================
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: OquaColors.surface,
                borderRadius: BorderRadius.circular(OquaRadius.md),
                border: Border.all(color: OquaColors.surfaceBorder),
              ),
              // 📱 Antes era un Row fijo de 3 Expanded — con menos de ~600px
              // de ancho quedan ilegibles. Wrap deja que cada filtro baje de
              // renglón cuando no entra, sin necesitar un breakpoint manual.
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextFormField(
                      controller: _busquedaController,
                      decoration: const InputDecoration(
                        labelText: 'Buscar por concepto (Ej: Cancha)...',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) =>
                          setState(() => _busquedaConcepto = v.toLowerCase()),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      initialValue: _filtroTipo,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de Movimiento',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Todos',
                          child: Text('Todos los movimientos'),
                        ),
                        DropdownMenuItem(
                          value: 'Cargo / Deuda',
                          child: Text('Solo Deudas ↗'),
                        ),
                        DropdownMenuItem(
                          value: 'Pago',
                          child: Text('Solo Pagos ↙'),
                        ),
                      ],
                      onChanged: (val) =>
                          setState(() => _filtroTipo = val ?? 'Todos'),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      initialValue: _filtroFecha,
                      decoration: const InputDecoration(
                        labelText: 'Período',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Todo',
                          child: Text('Todo el historial'),
                        ),
                        DropdownMenuItem(value: 'Hoy', child: Text('Solo Hoy')),
                        DropdownMenuItem(
                          value: '7dias',
                          child: Text('Últimos 7 días'),
                        ),
                        DropdownMenuItem(
                          value: '30dias',
                          child: Text('Últimos 30 días'),
                        ),
                      ],
                      onChanged: (val) =>
                          setState(() => _filtroFecha = val ?? 'Todo'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ==========================================
            // LISTADO DE MOVIMIENTOS FILTRADO
            // ==========================================
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: OquaColors.surface,
                  borderRadius: BorderRadius.circular(OquaRadius.md),
                  border: Border.all(color: OquaColors.surfaceBorder),
                ),
                child: StreamBuilder<QuerySnapshot>(
                  stream: _firestore
                      .collection(widget.coleccion)
                      .doc(widget.socioId)
                      .collection('cuenta_corriente')
                      .orderBy('fecha', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return const Center(
                        child: Text('Sin movimientos registrados.'),
                      );
                    }

                    final docsFiltrados = snapshot.data!.docs.where((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final tipo = data['tipo']?.toString() ?? '';
                      final concepto =
                          (data['concepto'] ?? data['detalle'])
                              ?.toString()
                              .toLowerCase() ??
                          '';
                      final Timestamp? timestamp = data['fecha'] as Timestamp?;
                      final fechaMov = timestamp?.toDate() ?? DateTime.now();

                      if (_filtroTipo != 'Todos' &&
                          !tipo.contains(_filtroTipo)) {
                        return false;
                      }
                      if (_busquedaConcepto.isNotEmpty &&
                          !concepto.contains(_busquedaConcepto)) {
                        return false;
                      }
                      return _evaluarFiltroFecha(fechaMov);
                    }).toList();

                    if (docsFiltrados.isEmpty) {
                      return const Center(
                        child: Text(
                          'Ningún movimiento coincide con los filtros.',
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: docsFiltrados.length,
                      separatorBuilder: (context, index) =>
                          const Divider(color: OquaColors.surfaceMuted),
                      itemBuilder: (context, index) {
                        final data =
                            docsFiltrados[index].data() as Map<String, dynamic>;
                        final String tipo = data['tipo'] ?? 'Movimiento';
                        // 🚨 Los escritores reales usan 'monto' (pos_caja_page,
                        // liquidacion_cuotas_service, plan_pago_dialog, etc.),
                        // no 'importe'.
                        final double importe =
                            (data['monto'] as num?)?.toDouble() ?? 0.0;
                        // 🚨 Idem: la descripción se guarda como 'detalle' en
                        // algunos flujos y 'concepto' en otros.
                        final String concepto =
                            (data['concepto'] ?? data['detalle'] ?? '')
                                .toString();
                        final Timestamp? t = data['fecha'] as Timestamp?;
                        final fecha = t?.toDate() ?? DateTime.now();
                        final String estado = data['estado']?.toString() ?? '';

                        // 🚨 Condición visual para pintar la deuda: además del
                        // monto negativo (pos_caja_page.dart,
                        // explorador_reservas_page.dart), liquidacion_cuotas_service.dart
                        // registra la cuota mensual con monto POSITIVO y
                        // 'estado': 'Pendiente' — sin este OR, esas cuotas se
                        // veían como un crédito (verde) en vez de una deuda.
                        final esDeuda =
                            importe < 0 ||
                            tipo == 'Cargo / Deuda' ||
                            estado == 'Pendiente';

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: esDeuda
                                ? OquaColors.dangerSoft
                                : OquaColors.successSoft,
                            child: Icon(
                              esDeuda
                                  ? Icons.arrow_upward
                                  : Icons.arrow_downward,
                              color: esDeuda
                                  ? OquaColors.danger
                                  : OquaColors.success,
                            ),
                          ),
                          title: Text(
                            concepto,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: OquaColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            '${fecha.day}/${fecha.month}/${fecha.year} • Tipo: $tipo',
                            style: const TextStyle(
                              color: OquaColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Text(
                            '${esDeuda ? "-" : "+"}\$${importe.abs().toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: esDeuda
                                  ? OquaColors.danger
                                  : OquaColors.success,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
