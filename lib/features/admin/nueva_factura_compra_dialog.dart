import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../../shared/fila_responsiva.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';
import '../inventario/movimiento_stock_service.dart';

// Modelo auxiliar para el desglose dinámico de percepciones de IIBB
class ItemPercepcionIIBB {
  String jurisdiccion;
  double monto;

  ItemPercepcionIIBB({required this.jurisdiccion, this.monto = 0.0});
}

// 📦 Ítem comprado: cierra el circuito factura → stock (antes la factura de
// compra sólo imputaba cta. cte. del proveedor, sin ingresar nada a
// Inventario). Cada fila que quede con producto + cantidad cargados se
// registra como un movimiento 'Compra' real (ver MovimientoStockService).
class ItemFacturaCompra {
  String? productoId;
  String productoNombre;
  int cantidad;
  double costoUnitario;

  ItemFacturaCompra({
    this.productoId,
    this.productoNombre = '',
    this.cantidad = 1,
    this.costoUnitario = 0.0,
  });

  double get subtotal => cantidad * costoUnitario;
}

class NuevaFacturaCompraDialog extends StatefulWidget {
  const NuevaFacturaCompraDialog({super.key});

  @override
  State<NuevaFacturaCompraDialog> createState() =>
      _NuevaFacturaCompraDialogState();
}

class _NuevaFacturaCompraDialogState extends State<NuevaFacturaCompraDialog> {
  final _formKey = GlobalKey<FormState>();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Selección de Proveedor
  String? _proveedorIdSeleccionado;
  Map<String, dynamic>? _proveedorData;

  // Cabecera
  String _tipoComprobante = 'Factura A';
  String _numeroComprobante = '';
  String _cuitProveedor = '';
  String _razonSocialProveedor = '';

  // Fechas
  DateTime _fechaEmision = DateTime.now();
  DateTime _fechaVencimiento = DateTime.now().add(const Duration(days: 30));

  // Desglose
  double _neto21 = 0.0;
  double _neto105 = 0.0;
  double _neto27 = 0.0;
  double _exento = 0.0;

  // Percepciones Nacionales
  double _percepcionIVA = 0.0;
  double _percepcionGanancias = 0.0;

  // Lista Dinámica de Percepciones IIBB por Jurisdicción
  final List<ItemPercepcionIIBB> _listaPercepcionesIIBB = [
    ItemPercepcionIIBB(jurisdiccion: 'ARBA (Bs. As.)'),
  ];

  // 📎 Comprobante adjunto (PDF/foto) — respaldo del comprobante original.
  static const int _tamanioMaximoBytes = 8 * 1024 * 1024; // 8 MB
  Uint8List? _comprobanteBytes;
  String? _comprobanteNombre;
  bool _guardando = false;

  // 📦 Ítems comprados (ingreso a stock): se cargan junto con la factura y,
  // al guardar, cada fila con producto + cantidad se convierte en un
  // movimiento 'Compra' real sobre Inventario.
  List<QueryDocumentSnapshot> _productosInventario = [];
  final List<ItemFacturaCompra> _itemsCompra = [ItemFacturaCompra()];

  @override
  void initState() {
    super.initState();
    _cargarProductosInventario();
  }

  Future<void> _cargarProductosInventario() async {
    final snap = await _firestore
        .collection('inventario_general')
        .orderBy('nombre')
        .get();
    if (mounted) setState(() => _productosInventario = snap.docs);
  }

  double get _totalItemsCompra =>
      _itemsCompra.fold(0.0, (acc, i) => acc + i.subtotal);

  final List<String> _jurisdiccionesDisponibles = [
    'ARBA (Bs. As.)',
    'AGIP (CABA)',
    'Córdoba',
    'Santa Fe',
    'Mendoza',
    'Entre Ríos',
    'Tucumán',
    'Salta',
    'Convenio Multilateral / Otra',
  ];

  // Métodos de cálculo acumulado
  double get _totalNeto => _neto21 + _neto105 + _neto27;
  double get _totalIVA =>
      (_neto21 * 0.21) + (_neto105 * 0.105) + (_neto27 * 0.27);
  double get _totalIIBB =>
      _listaPercepcionesIIBB.fold(0.0, (sum, item) => sum + item.monto);
  double get _totalPercepciones =>
      _percepcionIVA + _percepcionGanancias + _totalIIBB;
  double get _montoTotal =>
      _totalNeto + _totalIVA + _exento + _totalPercepciones;

  @override
  Widget build(BuildContext context) {
    return OquaDialog(
      maxWidth: 850,
      title: const Row(
        children: [
          Icon(Icons.receipt_long_rounded, color: OquaColors.aqua),
          SizedBox(width: 10),
          Text(
            'Carga Desagregada de Factura de Compra',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1️⃣ BUSCADOR DE PROVEEDORES DE PADRÓN
                _seccionTitulo('1. Selección de Proveedor (Padrón Central)'),
                _buildBuscadorProveedor(),
                if (_proveedorData != null) ...[
                  const SizedBox(height: 10),
                  _buildFichaResumenProveedor(),
                ],
                const SizedBox(height: 20),

                // 2️⃣ DATOS DE COMPROBANTE Y FECHAS
                _seccionTitulo('2. Datos del Comprobante & Fechas'),
                filaResponsiva(
                  flexes: const [2, 3],
                  [
                    DropdownButtonFormField<String>(
                      value: _tipoComprobante,
                      decoration: const InputDecoration(
                        labelText: 'Tipo Comprobante',
                        isDense: true,
                      ),
                      items:
                          [
                                'Factura A',
                                'Factura B',
                                'Factura C',
                                'Ticket X',
                                'Interno',
                              ]
                              .map(
                                (e) =>
                                    DropdownMenuItem(value: e, child: Text(e)),
                              )
                              .toList(),
                      onChanged: (v) => setState(() => _tipoComprobante = v!),
                    ),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'N° Comprobante (Ej: 0001-00001234)',
                        isDense: true,
                      ),
                      validator: (v) =>
                          v!.isEmpty ? 'Ingrese el número del comprobante' : null,
                      onChanged: (v) => _numeroComprobante = v,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                filaResponsiva([
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_rounded, size: 18),
                    label: Text(
                      'Emisión: ${DateFormat('dd/MM/yyyy').format(_fechaEmision)}',
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _fechaEmision,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) {
                        setState(() {
                          _fechaEmision = picked;
                          final int dias =
                              (_proveedorData?['diasVencimientoFactura']
                                      as num?)
                                  ?.toInt() ??
                              30;
                          _fechaVencimiento = picked.add(Duration(days: dias));
                        });
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(
                      Icons.event_available_rounded,
                      size: 18,
                      color: OquaColors.warning,
                    ),
                    label: Text(
                      'Vencimiento: ${DateFormat('dd/MM/yyyy').format(_fechaVencimiento)}',
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _fechaVencimiento,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) {
                        setState(() => _fechaVencimiento = picked);
                      }
                    },
                  ),
                ]),
                const SizedBox(height: 20),

                // 3️⃣ DESGLOSE BASES IMPONIBLES E IVA
                _seccionTitulo(
                  '3. Desglose de Base Imponible e IVA (Libro Compras)',
                ),
                filaResponsiva([
                  TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Neto Gravado 21%',
                      prefixText: '\$ ',
                      isDense: true,
                    ),
                    onChanged: (v) =>
                        setState(() => _neto21 = double.tryParse(v) ?? 0.0),
                  ),
                  TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Neto Gravado 10.5%',
                      prefixText: '\$ ',
                      isDense: true,
                    ),
                    onChanged: (v) =>
                        setState(() => _neto105 = double.tryParse(v) ?? 0.0),
                  ),
                  TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Neto Gravado 27%',
                      prefixText: '\$ ',
                      isDense: true,
                    ),
                    onChanged: (v) =>
                        setState(() => _neto27 = double.tryParse(v) ?? 0.0),
                  ),
                ]),
                const SizedBox(height: 12),
                TextFormField(
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Conceptos Exentos / No Gravados',
                    prefixText: '\$ ',
                    isDense: true,
                  ),
                  onChanged: (v) =>
                      setState(() => _exento = double.tryParse(v) ?? 0.0),
                ),
                const SizedBox(height: 20),

                // 4️⃣ PERCEPCIONES (CON LISTA DINÁMICA DE JURISDICCIONES IIBB)
                _seccionTitulo('4. Percepciones Sufridas en la Compra'),

                ..._listaPercepcionesIIBB.asMap().entries.map((entry) {
                  final int index = entry.key;
                  final ItemPercepcionIIBB item = entry.value;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            value: item.jurisdiccion,
                            decoration: InputDecoration(
                              labelText: 'Jurisdicción IIBB #${index + 1}',
                              isDense: true,
                            ),
                            items: _jurisdiccionesDisponibles
                                .map(
                                  (j) => DropdownMenuItem(
                                    value: j,
                                    child: Text(j),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => item.jurisdiccion = v!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Monto Percepción',
                              prefixText: '\$ ',
                              isDense: true,
                            ),
                            onChanged: (v) => setState(
                              () => item.monto = double.tryParse(v) ?? 0.0,
                            ),
                          ),
                        ),
                        if (_listaPercepcionesIIBB.length > 1)
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle,
                              color: OquaColors.danger,
                            ),
                            onPressed: () => setState(
                              () => _listaPercepcionesIIBB.removeAt(index),
                            ),
                          ),
                      ],
                    ),
                  );
                }),

                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _listaPercepcionesIIBB.add(
                        ItemPercepcionIIBB(jurisdiccion: 'AGIP (CABA)'),
                      );
                    });
                  },
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: OquaColors.aqua,
                  ),
                  label: const Text(
                    '+ Agregar Otra Jurisdicción IIBB',
                    style: TextStyle(
                      color: OquaColors.aqua,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // PERCEPCIONES NACIONALES
                filaResponsiva([
                  TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Percepción IVA',
                      prefixText: '\$ ',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(
                      () => _percepcionIVA = double.tryParse(v) ?? 0.0,
                    ),
                  ),
                  TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Percepción Ganancias',
                      prefixText: '\$ ',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(
                      () => _percepcionGanancias = double.tryParse(v) ?? 0.0,
                    ),
                  ),
                ]),
                const SizedBox(height: 20),

                // 5️⃣ ÍTEMS COMPRADOS (INGRESO A STOCK)
                _seccionTitulo('5. Ítems Comprados (ingreso a stock, opcional)'),
                ..._itemsCompra.asMap().entries.map((entry) {
                  final int index = entry.key;
                  final ItemFacturaCompra item = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue: item.productoId,
                            decoration: const InputDecoration(
                              labelText: 'Producto',
                              isDense: true,
                            ),
                            items: _productosInventario.map((doc) {
                              final data = doc.data() as Map<String, dynamic>;
                              return DropdownMenuItem(
                                value: doc.id,
                                child: Text(
                                  data['nombre']?.toString() ?? doc.id,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (id) {
                              final doc = _productosInventario.firstWhere(
                                (d) => d.id == id,
                              );
                              final data = doc.data() as Map<String, dynamic>;
                              setState(() {
                                item.productoId = id;
                                item.productoNombre =
                                    data['nombre']?.toString() ?? '';
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            initialValue: item.cantidad.toString(),
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Cantidad',
                              isDense: true,
                            ),
                            onChanged: (v) => item.cantidad =
                                int.tryParse(v) ?? item.cantidad,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            initialValue: item.costoUnitario == 0.0
                                ? ''
                                : item.costoUnitario.toString(),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Costo unit.',
                              prefixText: '\$ ',
                              isDense: true,
                            ),
                            onChanged: (v) => item.costoUnitario =
                                double.tryParse(v) ?? 0.0,
                          ),
                        ),
                        if (_itemsCompra.length > 1)
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle,
                              color: OquaColors.danger,
                            ),
                            onPressed: () => setState(
                              () => _itemsCompra.removeAt(index),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _itemsCompra.add(ItemFacturaCompra())),
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: OquaColors.aqua,
                  ),
                  label: const Text(
                    '+ Agregar Ítem',
                    style: TextStyle(
                      color: OquaColors.aqua,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // 6️⃣ COMPROBANTE ADJUNTO
                _seccionTitulo('6. Comprobante Adjunto (Respaldo)'),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _seleccionarComprobante,
                      icon: const Icon(Icons.attach_file_rounded, size: 18),
                      label: Text(
                        _comprobanteNombre == null
                            ? 'Adjuntar PDF / Foto'
                            : 'Cambiar Archivo',
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (_comprobanteNombre != null) ...[
                      Expanded(
                        child: Text(
                          _comprobanteNombre!,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: OquaColors.aqua,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18, color: OquaColors.danger),
                        tooltip: 'Quitar adjunto',
                        onPressed: () => setState(() {
                          _comprobanteBytes = null;
                          _comprobanteNombre = null;
                        }),
                      ),
                    ] else
                      const Text(
                        'Opcional, pero recomendado para auditoría.',
                        style: TextStyle(fontSize: 12, color: OquaColors.textSecondary),
                      ),
                  ],
                ),
                const SizedBox(height: 24),

                // 7️⃣ RESUMEN CONSOLIDADO DE TOTALES
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: OquaColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(OquaRadius.md),
                    border: Border.all(color: OquaColors.surfaceBorder),
                  ),
                  child: Column(
                    children: [
                      // 📱 spaceBetween con 3 textos amontonaba todo en un
                      // teléfono; Wrap deja que el que no entra baje de línea.
                      Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          Text(
                            'Neto Gravado: \$${_totalNeto.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'IVA Crédito: \$${_totalIVA.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: OquaColors.info,
                            ),
                          ),
                          if (_totalItemsCompra > 0)
                            Text(
                              'Ítems a stock: \$${_totalItemsCompra.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: OquaColors.success,
                              ),
                            ),
                          Text(
                            'Percep. IIBB Total: \$${_totalIIBB.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: OquaColors.warning,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'TOTAL COMPROBANTE:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            '\$${_montoTotal.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 22,
                              color: OquaColors.aqua,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        OquaButton(
          label: 'Guardar e Imputar Cta. Cte.',
          expand: false,
          loading: _guardando,
          onPressed: _guardando ? null : _guardarFacturaCompra,
        ),
      ],
    );
  }

  Future<void> _seleccionarComprobante() async {
    final resultado = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (resultado != null && resultado.files.first.bytes != null) {
      final bytes = resultado.files.first.bytes!;
      if (bytes.length > _tamanioMaximoBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El archivo supera los 8 MB permitidos. Elegí uno más liviano.',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
      setState(() {
        _comprobanteBytes = bytes;
        _comprobanteNombre = resultado.files.first.name;
      });
    }
  }

  Future<String?> _subirComprobante() async {
    if (_comprobanteBytes == null || _comprobanteNombre == null) return null;
    try {
      final extension = _comprobanteNombre!.contains('.')
          ? _comprobanteNombre!.split('.').last.toLowerCase()
          : 'pdf';
      final nombreFinal =
          'compra_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final ref = FirebaseStorage.instance.ref().child(
        'compras_facturas/$nombreFinal',
      );
      final metadata = SettableMetadata(
        contentType: extension == 'pdf'
            ? 'application/pdf'
            : 'image/$extension',
      );
      final uploadTask = await ref.putData(_comprobanteBytes!, metadata);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      debugPrint('Error subiendo comprobante de compra: $e');
      return null;
    }
  }

  // AUXILIARES DE INTERFAZ
  Widget _buildBuscadorProveedor() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('proveedores')
          .orderBy('razonSocial')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final docs = snapshot.data!.docs;

        if (docs.isEmpty) {
          return const Text(
            'No hay proveedores registrados. Utilice el botón "Padrón Proveedores (ABM)" para dar de alta uno.',
            style: TextStyle(color: OquaColors.danger, fontWeight: FontWeight.bold),
          );
        }

        return DropdownButtonFormField<String>(
          value: _proveedorIdSeleccionado,
          decoration: const InputDecoration(
            labelText: 'Seleccionar Proveedor del Padrón *',
            prefixIcon: Icon(Icons.store_rounded),
            isDense: true,
          ),
          items: docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return DropdownMenuItem<String>(
              value: doc.id,
              child: Text('${data['razonSocial']} (CUIT: ${data['cuit']})'),
            );
          }).toList(),
          onChanged: (id) {
            final docSel = docs.firstWhere((d) => d.id == id);
            final data = docSel.data() as Map<String, dynamic>;

            setState(() {
              _proveedorIdSeleccionado = id;
              _proveedorData = data;
              _cuitProveedor = data['cuit'] ?? '';
              _razonSocialProveedor = data['razonSocial'] ?? '';

              if (data['jurisdiccionIIBB'] != null) {
                _listaPercepcionesIIBB[0].jurisdiccion =
                    data['jurisdiccionIIBB'];
              }

              final int dias =
                  (data['diasVencimientoFactura'] as num?)?.toInt() ?? 30;
              _fechaVencimiento = _fechaEmision.add(Duration(days: dias));
            });
          },
          validator: (v) => v == null ? 'Seleccione un proveedor' : null,
        );
      },
    );
  }

  Widget _buildFichaResumenProveedor() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: OquaColors.mint,
        borderRadius: BorderRadius.circular(OquaRadius.sm),
        border: Border.all(color: OquaColors.aqua.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Condición IVA: ${_proveedorData?['condicionIVA'] ?? '-'}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: OquaColors.aqua,
            ),
          ),
          Text(
            'Días Crédito: ${_proveedorData?['diasVencimientoFactura'] ?? 30} días',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: OquaColors.aqua,
            ),
          ),
          Text(
            'CBU/Alias: ${_proveedorData?['alias'] ?? _proveedorData?['cbu'] ?? 'No registrado'}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: OquaColors.aqua,
            ),
          ),
        ],
      ),
    );
  }

  Widget _seccionTitulo(String titulo) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: OquaColors.aqua,
            ),
          ),
          const Divider(),
        ],
      ),
    );
  }

  // GUARDADO ATÓMICO EN FIRESTORE E IMPUTACIÓN EN CTA CTE
  Future<void> _guardarFacturaCompra() async {
    if (!_formKey.currentState!.validate()) return;

    final String numeroTrim = _numeroComprobante.trim();

    setState(() => _guardando = true);

    try {
      // 🚨 VALIDACIÓN ANTI-DUPLICADOS: antes se podía cargar dos veces el
      // mismo comprobante de un proveedor sin ningún aviso, duplicando la
      // deuda y el crédito fiscal.
      final duplicadoSnap = await _firestore
          .collection('compras_facturas')
          .where('proveedorId', isEqualTo: _proveedorIdSeleccionado)
          .where('numeroComprobante', isEqualTo: numeroTrim)
          .limit(1)
          .get();

      if (duplicadoSnap.docs.isNotEmpty) {
        if (mounted) {
          setState(() => _guardando = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Ya existe un comprobante N° $numeroTrim cargado para $_razonSocialProveedor. Revisá antes de volver a cargarlo.',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final String? comprobanteUrl = await _subirComprobante();

      final batch = _firestore.batch();
      final docFacturaRef = _firestore.collection('compras_facturas').doc();

      final List<Map<String, dynamic>> iibbDesglosado =
          _listaPercepcionesIIBB
              .where((item) => item.monto > 0)
              .map(
                (item) => {
                  'jurisdiccion': item.jurisdiccion,
                  'monto': item.monto,
                },
              )
              .toList();

      // 📦 Sólo las filas con producto elegido y cantidad positiva cuentan
      // como ítems reales — una fila vacía al final (la del "+ Agregar Ítem"
      // sin tocar) no debe generar ni el registro en la factura ni el
      // movimiento de stock.
      final itemsValidos = _itemsCompra
          .where((i) => i.productoId != null && i.cantidad > 0)
          .toList();

      final dataFactura = {
        'proveedorId': _proveedorIdSeleccionado,
        'items': itemsValidos
            .map(
              (i) => {
                'productoId': i.productoId,
                'productoNombre': i.productoNombre,
                'cantidad': i.cantidad,
                'costoUnitario': i.costoUnitario,
                'subtotal': i.subtotal,
              },
            )
            .toList(),
        'tipoComprobante': _tipoComprobante,
        'numeroComprobante': numeroTrim,
        'cuitProveedor': _cuitProveedor,
        'razonSocialProveedor': _razonSocialProveedor,
        'fechaEmision': Timestamp.fromDate(_fechaEmision),
        'fechaVencimiento': Timestamp.fromDate(_fechaVencimiento),
        'netoGravado21': _neto21,
        'netoGravado105': _neto105,
        'netoGravado27': _neto27,
        'netoGravadoTotal': _totalNeto,
        'ivaTotal': _totalIVA,
        'exento': _exento,
        'percepcionesIIBBDesglose': iibbDesglosado,
        'percepcionIIBBTotal': _totalIIBB,
        'percepcionIVA': _percepcionIVA,
        'percepcionGanancias': _percepcionGanancias,
        'percepcionesTotal': _totalPercepciones,
        'montoTotal': _montoTotal,
        'saldoPendiente': _montoTotal,
        'estadoPago': 'PENDIENTE',
        'comprobanteUrl': comprobanteUrl,
        'creadoEl': FieldValue.serverTimestamp(),
      };

      batch.set(docFacturaRef, dataFactura);

      // Impacto Transaccional en Cta. Cte. Proveedores
      final ctaCteRef = _firestore.collection('cta_cte_proveedores').doc();
      batch.set(ctaCteRef, {
        'proveedorId': _proveedorIdSeleccionado,
        'cuitProveedor': _cuitProveedor,
        'razonSocial': _razonSocialProveedor,
        'fecha': Timestamp.fromDate(_fechaEmision),
        'tipoMovimiento': 'COMPRA_FACTURA',
        'comprobanteId': docFacturaRef.id,
        'descripcion': 'Factura $_tipoComprobante N° $numeroTrim',
        'montoHaber': _montoTotal,
        'montoDebe': 0.0,
      });

      await batch.commit();

      // 📦 Ingreso a stock: un movimiento 'Compra' por ítem, referenciando
      // esta factura (mismo servicio que ya usa el alta manual desde
      // Inventario — ver movimiento_stock_service.dart).
      for (final item in itemsValidos) {
        await MovimientoStockService.registrarCompra(
          productoId: item.productoId!,
          productoNombre: item.productoNombre,
          cantidad: item.cantidad,
          costoUnitario: item.costoUnitario,
          proveedorId: _proveedorIdSeleccionado,
          fecha: _fechaEmision,
        );
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar la factura: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
