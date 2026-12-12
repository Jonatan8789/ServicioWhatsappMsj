import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'inventario_general_model.dart';
import 'movimiento_stock_service.dart';
import 'historial_precio_service.dart';
import 'vida_util_mantenimiento_page.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class InventarioGeneralPage extends StatefulWidget {
  // Permite abrir la pantalla ya filtrada por un tipo puntual (ej. el
  // "Pro-Shop (Stock)" del menú de Pádel, que quiere entrar derecho a ver
  // sólo paletas/pelotas sin que el staff tenga que elegir el filtro a mano).
  final String? filtroInicial;

  const InventarioGeneralPage({super.key, this.filtroInicial});

  @override
  State<InventarioGeneralPage> createState() => _InventarioGeneralPageState();
}

class _InventarioGeneralPageState extends State<InventarioGeneralPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late String _filtroTipo = widget.filtroInicial ?? 'Todos';
  String _filtroUbicacion = 'Todas';
  String _searchQuery = '';

  final List<String> _tiposInventario = [
    'Todos',
    'Buffet',
    'Pro-Shop / Indumentaria',
    'Insumos / Mantenimiento',
    'Artículos de Alquiler',
  ];
  final List<String> _ubicaciones = [
    'Todas',
    'Depósito Central',
    'Barra Buffet',
    'Mostrador Recepción',
  ];

  // 🛒 Registrar compra/reposición: a diferencia de editar el stock a mano
  // (que queda como 'Ajuste Manual', mismo tipo que una corrección por
  // rotura/conteo), esto deja un movimiento 'Compra' distinguible, que es
  // lo que permite calcular la vida útil del insumo en
  // vida_util_mantenimiento_page.dart.
  void _registrarCompraInsumo(InventarioGeneralModel articulo) {
    final formKey = GlobalKey<FormState>();
    final cantidadCtrl = TextEditingController(text: '1');
    final costoCtrl = TextEditingController(
      text: articulo.precioCosto > 0
          ? articulo.precioCosto.toStringAsFixed(0)
          : '',
    );
    DateTime fechaCompra = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => OquaDialog(
          title: Text('Registrar compra — ${articulo.nombre}'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: cantidadCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Cantidad comprada',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Requerido',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: costoCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Costo unitario (opcional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Fecha de compra: ${fechaCompra.toString().substring(0, 10)}',
                  ),
                  trailing: const Icon(Icons.calendar_month_rounded),
                  onTap: () async {
                    final elegida = await showDatePicker(
                      context: context,
                      initialDate: fechaCompra,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (elegida != null) {
                      setModalState(() => fechaCompra = elegida);
                    }
                  },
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
              style: ElevatedButton.styleFrom(
                backgroundColor: OquaColors.aqua,
              ),
              onPressed: () async {
                if (!(formKey.currentState?.validate() ?? false)) return;
                final cantidad = int.parse(cantidadCtrl.text);
                final costo = double.tryParse(costoCtrl.text);
                Navigator.pop(context);
                await MovimientoStockService.registrarCompra(
                  productoId: articulo.id,
                  productoNombre: articulo.nombre,
                  cantidad: cantidad,
                  costoUnitario: costo,
                  usuario: FirebaseAuth.instance.currentUser?.email,
                  fecha: fechaCompra,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Compra registrada: +$cantidad ${articulo.nombre}',
                      ),
                    ),
                  );
                }
              },
              child: const Text(
                'Registrar',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarFormularioArticulo([InventarioGeneralModel? articulo]) {
    final _formKey = GlobalKey<FormState>();
    final _nombreCtrl = TextEditingController(text: articulo?.nombre ?? '');
    final _descCtrl = TextEditingController(text: articulo?.descripcion ?? '');
    final _precioVentaCtrl = TextEditingController(
      text: articulo?.precioVenta != null
          ? articulo!.precioVenta.toStringAsFixed(0)
          : '',
    );
    final _precioCostoCtrl = TextEditingController(
      text: articulo?.precioCosto != null
          ? articulo!.precioCosto.toStringAsFixed(0)
          : '',
    );
    final _stockActualCtrl = TextEditingController(
      text: articulo?.stockActual?.toString() ?? '0',
    );
    final _stockMinimoCtrl = TextEditingController(
      text: articulo?.stockMinimo?.toString() ?? '5',
    );
    final _codBarrasCtrl = TextEditingController(
      text: articulo?.codigoBarras ?? '',
    );
    final _codInternoCtrl = TextEditingController(
      text: articulo?.codigoInterno ?? '',
    );

    String _tipoSel = articulo?.tipoInventario ?? 'Buffet';
    String _deporteProShopSel = articulo?.deporteProShop ?? '';
    String _ubicSel = articulo?.ubicacion ?? 'Depósito Central';
    String _categoriaCtrl = articulo?.categoria ?? 'Varios';
    String? _proveedorId = articulo?.proveedorId;
    bool _esCombo = articulo?.esCombo ?? false;
    bool _disponible = articulo?.disponible ?? true;
    List<ComponenteComboGeneral> _componentesSeleccionados =
        articulo?.componentes != null
        ? List<ComponenteComboGeneral>.from(articulo!.componentes)
        : [];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => OquaDialog(
          maxWidth: 650,
          title: Text(
            articulo == null
                ? '⚙️ Dar de Alta en Inventario Central'
                : '📝 Editar Ítem de Inventario',
          ),
          content: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    title: const Text(
                      '¿Es un Combo / Pack Articulado?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: OquaColors.petrol,
                      ),
                    ),
                    subtitle: const Text(
                      'Agrupa sub-artículos del inventario central para descontar stock en lote.',
                    ),
                    value: _esCombo,
                    activeColor: OquaColors.petrol,
                    onChanged: (v) => setModalState(() => _esCombo = v),
                  ),
                  const Divider(),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _nombreCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del Artículo / Insumo',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v!.isEmpty ? 'Campo obligatorio' : null,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _tipoSel,
                          decoration: const InputDecoration(
                            labelText: 'Tipo de Inventario',
                            border: OutlineInputBorder(),
                          ),
                          items: _tiposInventario
                              .where((t) => t != 'Todos')
                              .map(
                                (t) =>
                                    DropdownMenuItem(value: t, child: Text(t)),
                              )
                              .toList(),
                          onChanged: (v) => setModalState(() => _tipoSel = v!),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _ubicSel,
                          decoration: const InputDecoration(
                            labelText: 'Ubicación / Destino',
                            border: OutlineInputBorder(),
                          ),
                          items: _ubicaciones
                              .where((u) => u != 'Todas')
                              .map(
                                (u) =>
                                    DropdownMenuItem(value: u, child: Text(u)),
                              )
                              .toList(),
                          onChanged: (v) => setModalState(() => _ubicSel = v!),
                        ),
                      ),
                    ],
                  ),
                  if (_tipoSel == tipoInventarioProShop) ...[
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _deporteProShopSel.isEmpty
                          ? null
                          : _deporteProShopSel,
                      decoration: const InputDecoration(
                        labelText: 'Deporte (Pro-Shop)',
                        border: OutlineInputBorder(),
                        hintText:
                            'Sin asignar: sólo se vende desde Caja, no aparece en ninguna reserva rápida',
                      ),
                      items: deportesProShop
                          .map(
                            (d) =>
                                DropdownMenuItem(value: d, child: Text(d)),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setModalState(() => _deporteProShopSel = v ?? ''),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _codBarrasCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Código de Barras (EAN)',
                            prefixIcon: Icon(Icons.qr_code),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _codInternoCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Código Interno / SKU',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _precioCostoCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Costo Reposición (\$ Neto)',
                            prefixIcon: Icon(Icons.inventory),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _precioVentaCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Precio de Venta (\$ PVP)',
                            prefixIcon: Icon(
                              Icons.attach_money,
                              color: OquaColors.success,
                            ),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (!_esCombo) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _stockActualCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Stock Físico Inicial',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _stockMinimoCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Punto de Alerta (Mínimo)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  // LÓGICA DE DETALLE DINÁMICO DE COMBOS (SACADA DE BUFFET PARA INVENTARIO GENERAL)
                  if (_esCombo) ...[
                    const SizedBox(height: 16),
                    StreamBuilder<QuerySnapshot>(
                      stream: _firestore
                          .collection('inventario_general')
                          .snapshots(),
                      builder: (context, snapSub) {
                        if (!snapSub.hasData)
                          return const LinearProgressIndicator();
                        final disponibles = snapSub.data!.docs
                            .where((d) => d.id != (articulo?.id ?? ''))
                            .toList();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Componentes del Combo General:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: OquaColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: OquaColors.surfaceMuted,
                                border: Border.all(
                                  color: OquaColors.surfaceBorder,
                                ),
                                borderRadius: BorderRadius.circular(
                                  OquaRadius.sm,
                                ),
                              ),
                              child: Column(
                                children: [
                                  ListView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: _componentesSeleccionados.length,
                                    itemBuilder: (context, cIdx) {
                                      final comp =
                                          _componentesSeleccionados[cIdx];
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4.0,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: DropdownButtonFormField<String>(
                                                value:
                                                    comp
                                                        .itemInventarioId
                                                        .isEmpty
                                                    ? null
                                                    : comp.itemInventarioId,
                                                decoration:
                                                    const InputDecoration(
                                                      border:
                                                          OutlineInputBorder(),
                                                      isDense: true,
                                                    ),
                                                items: disponibles
                                                    .map(
                                                      (d) => DropdownMenuItem(
                                                        value: d.id,
                                                        child: Text(
                                                          d['nombre'] ?? '',
                                                        ),
                                                      ),
                                                    )
                                                    .toList(),
                                                onChanged: (v) => setModalState(
                                                  () =>
                                                      _componentesSeleccionados[cIdx] =
                                                          ComponenteComboGeneral(
                                                            itemInventarioId:
                                                                v!,
                                                            cantidad:
                                                                comp.cantidad,
                                                          ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            SizedBox(
                                              width: 80,
                                              child: TextFormField(
                                                initialValue: comp.cantidad
                                                    .toString(),
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration:
                                                    const InputDecoration(
                                                      labelText: 'Cant',
                                                      border:
                                                          OutlineInputBorder(),
                                                      isDense: true,
                                                    ),
                                                onChanged: (v) =>
                                                    comp
                                                        .itemInventarioId
                                                        .isNotEmpty
                                                    ? _componentesSeleccionados[cIdx] =
                                                          ComponenteComboGeneral(
                                                            itemInventarioId: comp
                                                                .itemInventarioId,
                                                            cantidad:
                                                                int.tryParse(
                                                                  v,
                                                                ) ??
                                                                1,
                                                          )
                                                    : null,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.delete,
                                                color: OquaColors.danger,
                                              ),
                                              onPressed: () => setModalState(
                                                () => _componentesSeleccionados
                                                    .removeAt(cIdx),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                  TextButton.icon(
                                    icon: const Icon(Icons.add),
                                    label: const Text('Añadir Componente'),
                                    onPressed: () => setModalState(
                                      () => _componentesSeleccionados.add(
                                        ComponenteComboGeneral(
                                          itemInventarioId: '',
                                          cantidad: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            OquaButton(
              label: 'Guardar Máster',
              expand: false,
              onPressed: () async {
                if (_formKey.currentState!.validate()) {
                  final data = {
                    'nombre': _nombreCtrl.text.trim(),
                    'descripcion': _descCtrl.text.trim(),
                    'categoria': _categoriaCtrl,
                    'tipoInventario': _tipoSel,
                    'ubicacion': _ubicSel,
                    'precioVenta':
                        double.tryParse(_precioVentaCtrl.text) ?? 0.0,
                    'precioCosto':
                        double.tryParse(_precioCostoCtrl.text) ?? 0.0,
                    'stockActual': _esCombo
                        ? 0
                        : (int.tryParse(_stockActualCtrl.text) ?? 0),
                    'stockMinimo': _esCombo
                        ? 0
                        : (int.tryParse(_stockMinimoCtrl.text) ?? 5),
                    'codigoBarras': _codBarrasCtrl.text.trim(),
                    'codigoInterno': _codInternoCtrl.text.trim(),
                    'esCombo': _esCombo,
                    'componentes': _esCombo
                        ? _componentesSeleccionados
                              .map((c) => c.toMap())
                              .toList()
                        : [],
                    'disponible': _disponible,
                    'requiereCocina':
                        _tipoSel == 'Buffet' &&
                        (_categoriaCtrl == 'Minutas' ||
                            _categoriaCtrl == 'Menú Diario'),
                    'deporteProShop': _tipoSel == tipoInventarioProShop
                        ? _deporteProShopSel
                        : '',
                  };

                  final String usuarioActual =
                      FirebaseAuth.instance.currentUser?.email ?? 'Admin';
                  final int stockNuevo = data['stockActual'] as int;

                  if (articulo == null) {
                    final nuevoDoc = await _firestore
                        .collection('inventario_general')
                        .add(data);
                    if (stockNuevo != 0) {
                      await MovimientoStockService.registrarMovimiento(
                        productoId: nuevoDoc.id,
                        productoNombre: data['nombre'] as String,
                        tipo: 'Alta Inicial',
                        cantidad: stockNuevo,
                        usuario: usuarioActual,
                      );
                    }
                  } else {
                    await _firestore
                        .collection('inventario_general')
                        .doc(articulo.id)
                        .update(data);
                    // 🚨 Sólo se audita cuando el número realmente cambió a
                    // mano (esta pantalla no es una venta ni un combo).
                    final int delta = stockNuevo - articulo.stockActual;
                    if (delta != 0) {
                      await MovimientoStockService.registrarMovimiento(
                        productoId: articulo.id,
                        productoNombre: data['nombre'] as String,
                        tipo: 'Ajuste Manual',
                        cantidad: delta,
                        usuario: usuarioActual,
                      );
                    }
                    await HistorialPrecioService.registrarCambio(
                      productoId: articulo.id,
                      productoNombre: data['nombre'] as String,
                      tipo: 'Ajuste Manual',
                      precioCostoAnterior: articulo.precioCosto,
                      precioCostoNuevo: data['precioCosto'] as double,
                      precioVentaAnterior: articulo.precioVenta,
                      precioVentaNuevo: data['precioVenta'] as double,
                      usuario: usuarioActual,
                    );
                  }
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // 🚀 AJUSTE MASIVO DE PRECIOS POR PORCENTAJE — versión a nivel de Central
  // de Inventario (antes sólo existía en Menú Buffet, acotado a sus propias
  // categorías fijas). Acá filtra por Tipo de Inventario, Ubicación y
  // Categoría (la lista de categorías sale de los artículos ya cargados, no
  // es una lista fija), y cada cambio queda auditado en 'historial_precios'
  // además de actualizar el PVP.
  void _mostrarDialogoAjusteMasivo() async {
    final snapshotInicial = await _firestore
        .collection('inventario_general')
        .get();
    final categoriasDisponibles =
        snapshotInicial.docs
            .map((d) => (d.data()['categoria'] as String?) ?? 'Varios')
            .toSet()
            .toList()
          ..sort();

    String tipoSel = 'Todos';
    String ubicSel = 'Todas';
    String catSel = 'Todas';
    final porcentajeCtrl = TextEditingController(text: '10');

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => OquaDialog(
          title: const Row(
            children: [
              Icon(Icons.trending_up_rounded, color: OquaColors.aqua),
              SizedBox(width: 8),
              Text('Ajuste Masivo de Precios'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Incrementá o reducí (usá un porcentaje negativo) el Precio de Venta de todos los artículos que coincidan con estos filtros:',
                style: TextStyle(fontSize: 13, color: OquaColors.textSecondary),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: tipoSel,
                decoration: const InputDecoration(
                  labelText: 'Tipo de Inventario',
                  border: OutlineInputBorder(),
                ),
                items: _tiposInventario
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setModalState(() => tipoSel = v!),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: ubicSel,
                decoration: const InputDecoration(
                  labelText: 'Ubicación',
                  border: OutlineInputBorder(),
                ),
                items: _ubicaciones
                    .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                    .toList(),
                onChanged: (v) => setModalState(() => ubicSel = v!),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: catSel,
                decoration: const InputDecoration(
                  labelText: 'Categoría',
                  border: OutlineInputBorder(),
                ),
                items: ['Todas', ...categoriasDisponibles]
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setModalState(() => catSel = v!),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: porcentajeCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Porcentaje de Variación (%)',
                  hintText: 'Ej: 10 o -5',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.percent_rounded),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: OquaColors.petrol,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final double porcentaje =
                    double.tryParse(porcentajeCtrl.text.trim()) ?? 0.0;
                if (porcentaje == 0) return;

                Navigator.pop(ctx);

                final String usuarioActual =
                    FirebaseAuth.instance.currentUser?.email ?? 'Admin';
                final snapshot = await _firestore
                    .collection('inventario_general')
                    .get();

                final batch = _firestore.batch();
                int modificados = 0;

                for (var doc in snapshot.docs) {
                  final item = InventarioGeneralModel.fromFirestore(doc);
                  final matchTipo =
                      tipoSel == 'Todos' || item.tipoInventario == tipoSel;
                  final matchUbic =
                      ubicSel == 'Todas' || item.ubicacion == ubicSel;
                  final matchCat =
                      catSel == 'Todas' || item.categoria == catSel;
                  if (!(matchTipo && matchUbic && matchCat)) continue;
                  if (item.precioVenta <= 0) continue;

                  final double nuevoPrecio =
                      item.precioVenta +
                      (item.precioVenta * (porcentaje / 100));
                  batch.update(doc.reference, {'precioVenta': nuevoPrecio});
                  HistorialPrecioService.registrarCambioEnBatch(
                    batch,
                    productoId: item.id,
                    productoNombre: item.nombre,
                    tipo: 'Ajuste Masivo %',
                    precioCostoAnterior: item.precioCosto,
                    precioCostoNuevo: item.precioCosto,
                    precioVentaAnterior: item.precioVenta,
                    precioVentaNuevo: nuevoPrecio,
                    usuario: usuarioActual,
                  );
                  modificados++;
                }

                await batch.commit();

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '✅ Se actualizaron $modificados artículos ($porcentaje%).',
                      ),
                      backgroundColor: OquaColors.success,
                    ),
                  );
                }
              },
              child: const Text('Aplicar Variación'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: OquaColors.aqua,
        onPressed: () => _mostrarFormularioArticulo(),
        icon: const Icon(Icons.add_box_rounded, color: Colors.white),
        label: const Text(
          'Alta de Inventario Central',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 📱 Debajo de este ancho la barra de filtros (buscador + 2
          // desplegables apretados en un Row fijo flex:3/2/2) queda
          // impracticable: se reemplaza por un Wrap para que cada control
          // baje de renglón cuando no entra a lo ancho.
          final bool esMovil = constraints.maxWidth < 700;
          final double padding = esMovil ? 16.0 : 32.0;
          final double anchoDisponible = constraints.maxWidth - (padding * 2);
          // Dos desplegables por renglón sólo si cada uno conserva un ancho
          // usable; si no, ocupan el renglón completo.
          final double anchoMitad = (anchoDisponible - 12) / 2;
          final double anchoFiltro = anchoMitad >= 240
              ? anchoMitad
              : anchoDisponible;

          final Widget campoBusqueda = TextField(
            decoration: InputDecoration(
              hintText: 'Buscar por Nombre, Código de Barras o SKU...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: OquaColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: OquaColors.surfaceBorder),
              ),
            ),
            onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
          );

          final Widget filtroTipo = DropdownButtonFormField<String>(
            value: _filtroTipo,
            decoration: const InputDecoration(
              labelText: 'Filtrar por Depósito / Tipo',
              filled: true,
              fillColor: OquaColors.surface,
              border: OutlineInputBorder(),
            ),
            items: _tiposInventario
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) => setState(() => _filtroTipo = v!),
          );

          final Widget filtroUbicacion = DropdownButtonFormField<String>(
            value: _filtroUbicacion,
            decoration: const InputDecoration(
              labelText: 'Filtrar por Ubicación',
              filled: true,
              fillColor: OquaColors.surface,
              border: OutlineInputBorder(),
            ),
            items: _ubicaciones
                .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                .toList(),
            onChanged: (v) => setState(() => _filtroUbicacion = v!),
          );

          return Padding(
            padding: EdgeInsets.all(padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '🗃️ Central Única de Inventario',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: OquaColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Explorador logístico maestro del club. Controlá mercadería de Buffet, Pro-Shop, Insumos y Alquileres de forma unificada.',
                            style: TextStyle(
                              color: OquaColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: OquaColors.petrol,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      onPressed: _mostrarDialogoAjusteMasivo,
                      icon: const Icon(Icons.trending_up_rounded, size: 18),
                      label: const Text(
                        'Ajuste Masivo de Precios',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: OquaColors.petrol,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const VidaUtilMantenimientoPage(),
                        ),
                      ),
                      icon: const Icon(Icons.timelapse_rounded, size: 18),
                      label: const Text(
                        'Vida Útil (Mantenimiento)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // FILTROS AVANZADOS DE CENTRALIZACIÓN
                if (esMovil)
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      SizedBox(width: anchoDisponible, child: campoBusqueda),
                      SizedBox(width: anchoFiltro, child: filtroTipo),
                      SizedBox(width: anchoFiltro, child: filtroUbicacion),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(flex: 3, child: campoBusqueda),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: filtroTipo),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: filtroUbicacion),
                    ],
                  ),
                const SizedBox(height: 24),

                // EXPLORADOR EN FORMATO TABLA DE CONTROL DE AUDITORÍA
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: OquaColors.surface,
                      borderRadius: BorderRadius.circular(OquaRadius.md),
                      border: Border.all(color: OquaColors.surfaceBorder),
                    ),
                    child: StreamBuilder<QuerySnapshot>(
                      stream: _firestore
                          .collection('inventario_general')
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        final docs = snapshot.data!.docs;

                        List<InventarioGeneralModel> filtrados = [];
                        for (var d in docs) {
                          final item = InventarioGeneralModel.fromFirestore(d);
                          final matchTipo =
                              _filtroTipo == 'Todos' ||
                              item.tipoInventario == _filtroTipo;
                          final matchUbic =
                              _filtroUbicacion == 'Todas' ||
                              item.ubicacion == _filtroUbicacion;
                          final matchBusqueda =
                              _searchQuery.isEmpty ||
                              item.nombre.toLowerCase().contains(
                                _searchQuery,
                              ) ||
                              item.codigoBarras.contains(_searchQuery) ||
                              item.codigoInterno.toLowerCase().contains(
                                _searchQuery,
                              );

                          if (matchTipo && matchUbic && matchBusqueda) {
                            filtrados.add(item);
                          }
                        }

                        if (filtrados.isEmpty)
                          return const Center(
                            child: Text(
                              'No hay artículos que coincidan con la búsqueda.',
                            ),
                          );

                        return ListView.separated(
                          itemCount: filtrados.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final item = filtrados[idx];
                            final bool critico =
                                !item.esCombo &&
                                item.stockActual <= item.stockMinimo;

                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: item.esCombo
                                    ? OquaColors.warningSoft
                                    : (critico
                                          ? OquaColors.dangerSoft
                                          : OquaColors.infoSoft),
                                child: Icon(
                                  item.esCombo
                                      ? Icons.local_fire_department
                                      : (item.tipoInventario.contains('Shop')
                                            ? Icons.shopping_bag
                                            : Icons.inventory_2),
                                  color: item.esCombo
                                      ? OquaColors.warning
                                      : (critico
                                            ? OquaColors.danger
                                            : OquaColors.info),
                                ),
                              ),
                              title: Text(
                                item.nombre,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                item.tipoInventario == tipoInventarioProShop
                                    ? 'SKU: ${item.codigoInterno.isEmpty ? '-' : item.codigoInterno} | Sector: ${item.tipoInventario} ➔ ${item.ubicacion} | Deporte: ${item.deporteProShop.isEmpty ? 'Sin asignar' : item.deporteProShop}'
                                    : 'SKU: ${item.codigoInterno.isEmpty ? '-' : item.codigoInterno} | Sector: ${item.tipoInventario} ➔ ${item.ubicacion}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        item.esCombo
                                            ? '🔥 PACK COMBO'
                                            : 'Stock: ${item.stockActual} un.',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: critico
                                              ? OquaColors.danger
                                              : OquaColors.textPrimary,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        'PVP: \$${item.precioVenta.toStringAsFixed(0)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: OquaColors.aqua,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 16),
                                  if (item.tipoInventario ==
                                      tipoInventarioMantenimiento)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.add_shopping_cart,
                                        color: OquaColors.aqua,
                                      ),
                                      tooltip: 'Registrar compra/reposición',
                                      onPressed: () =>
                                          _registrarCompraInsumo(item),
                                    ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_note,
                                      color: OquaColors.textSecondary,
                                    ),
                                    onPressed: () =>
                                        _mostrarFormularioArticulo(item),
                                  ),
                                ],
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
          );
        },
      ),
    );
  }
}
