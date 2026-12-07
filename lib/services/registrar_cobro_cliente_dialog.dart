import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'sugerencia_fiscal_service.dart';
import '../shared/mercado_pago_dialog.dart';

/// Registrar un cobro contra la cuenta corriente de un Cliente no-socio —
/// análogo a CobroManualAdelantadoDialog (socios) pero sin la lógica de
/// "cuota mensual" (mes/año, período, match contra una deuda de
/// liquidación automática): un Cliente no tiene cuota social, así que acá
/// sólo se registra un pago genérico que resta de la deuda acumulada.
class RegistrarCobroClienteDialog extends StatefulWidget {
  final String clienteId;
  final String nombreCliente;
  final String dniCliente;
  final double montoSugerido;

  const RegistrarCobroClienteDialog({
    super.key,
    required this.clienteId,
    required this.nombreCliente,
    required this.dniCliente,
    required this.montoSugerido,
  });

  @override
  State<RegistrarCobroClienteDialog> createState() =>
      _RegistrarCobroClienteDialogState();
}

class _RegistrarCobroClienteDialogState
    extends State<RegistrarCobroClienteDialog> {
  final _firestore = FirebaseFirestore.instance;
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _montoCtrl;
  String _medioPago = 'Efectivo';
  bool _procesando = false;
  bool _emitirFacturaFiscal = false;

  @override
  void initState() {
    super.initState();
    _montoCtrl = TextEditingController(
      text: widget.montoSugerido.toStringAsFixed(2),
    );
    _emitirFacturaFiscal = esMedioPagoElectronico(_medioPago);
  }

  Future<void> _procesarCobro() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _procesando = true);
    final double monto = double.parse(_montoCtrl.text);

    try {
      String? caeFactura;
      String? vencimientoCaeFactura;
      num? nroFacturaLegal;
      num? puntoVentaLegal;
      num? tipoComprobanteLegal;
      if (_emitirFacturaFiscal) {
        try {
          final hoy = DateTime.now();
          final String periodoDesde =
              "${hoy.year}${hoy.month.toString().padLeft(2, '0')}01";
          final DateTime ultimoDiaMes = DateTime(hoy.year, hoy.month + 1, 0);
          final String periodoHasta =
              "${hoy.year}${hoy.month.toString().padLeft(2, '0')}${ultimoDiaMes.day.toString().padLeft(2, '0')}";
          final resp = await FirebaseFunctions.instance
              .httpsCallable('emitirFacturaArca')
              .call({
                'total': monto,
                'socioDni': widget.dniCliente,
                'concepto': 1, // Producto/servicio genérico (no es cuota)
                'periodoDesde': periodoDesde,
                'periodoHasta': periodoHasta,
              });
          if (resp.data['success'] == true) {
            caeFactura = resp.data['cae'];
            vencimientoCaeFactura = resp.data['vencimientoCae'];
            nroFacturaLegal = resp.data['nroFactura'];
            puntoVentaLegal = resp.data['puntoVenta'];
            tipoComprobanteLegal = resp.data['tipoComprobante'];
          } else if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'No se pudo obtener el CAE (${resp.data['error'] ?? 'error desconocido'}). El cobro se registrará como comprobante no fiscal.',
                ),
                backgroundColor: Colors.orange,
              ),
            );
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Error al solicitar CAE: $e. El cobro se registrará como comprobante no fiscal.',
                ),
                backgroundColor: Colors.orange,
              ),
            );
          }
        }
      }

      final batch = _firestore.batch();
      final ctaCteRef = _firestore
          .collection('clientes')
          .doc(widget.clienteId)
          .collection('cuenta_corriente')
          .doc();

      batch.set(ctaCteRef, {
        'fecha': DateTime.now(),
        'tipo': 'Cobro Manual',
        'concepto': 'Pago Cuenta Corriente',
        'monto': monto,
        'estado': 'Pagado',
        'medioPago': _medioPago,
        'origen': 'RECEPCION_MANUAL',
        'facturadoArca': _emitirFacturaFiscal && caeFactura != null,
        'cae': caeFactura ?? (_emitirFacturaFiscal ? 'ERROR_CAE' : 'NO_FISCAL'),
        if (vencimientoCaeFactura != null)
          'vencimientoCae': vencimientoCaeFactura,
        if (nroFacturaLegal != null) 'nroFacturaLegal': nroFacturaLegal,
        if (puntoVentaLegal != null) 'puntoVentaLegal': puntoVentaLegal,
        if (tipoComprobanteLegal != null)
          'tipoComprobanteLegal': tipoComprobanteLegal,
      });

      batch.update(_firestore.collection('clientes').doc(widget.clienteId), {
        'saldoCuentaCorriente': FieldValue.increment(monto),
      });

      final cajaRef = _firestore.collection('caja_movimientos').doc();
      batch.set(cajaRef, {
        'tipo': 'INGRESO',
        'categoria': 'Cobro Cuenta Corriente (Cliente)',
        'monto': monto,
        'medioPago': _medioPago,
        'concepto': 'Cobro cuenta corriente - ${widget.nombreCliente}',
        'fecha': DateTime.now(),
        'clienteId': widget.clienteId,
      });

      await batch.commit();

      if (_medioPago == 'Mercado Pago' && mounted) {
        await mostrarSelectorCobroMercadoPago(
          context,
          ruta: 'clientes/${widget.clienteId}/cuenta_corriente/${ctaCteRef.id}',
          campoMonto: 'monto',
          campoMedioPago: 'medioPago',
          concepto: 'Cuenta Corriente - ${widget.nombreCliente}',
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Cobro registrado.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Cobro Manual - ${widget.nombreCliente}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _montoCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Monto a Cobrar',
                prefixText: '\$ ',
              ),
              validator: (v) => v == null || v.isEmpty ? 'Requerido' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _medioPago,
              decoration: const InputDecoration(labelText: 'Medio de Pago'),
              items: [
                'Efectivo',
                'Mercado Pago',
                'Transferencia',
                'Tarjeta',
              ].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
              onChanged: (v) => setState(() {
                _medioPago = v!;
                _emitirFacturaFiscal = esMedioPagoElectronico(_medioPago);
              }),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Emitir Factura Fiscal (ARCA)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              subtitle: Text(
                _emitirFacturaFiscal
                    ? 'Se solicitará el CAE a ARCA al confirmar el cobro.'
                    : 'Se registra como comprobante interno, sin CAE.',
                style: const TextStyle(fontSize: 11),
              ),
              value: _emitirFacturaFiscal,
              onChanged: (v) => setState(() => _emitirFacturaFiscal = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _procesando ? null : _procesarCobro,
          child: _procesando
              ? const CircularProgressIndicator()
              : const Text('Registrar Cobro'),
        ),
      ],
    );
  }
}
