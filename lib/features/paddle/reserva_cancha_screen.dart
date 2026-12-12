import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../inventario/inventario_general_model.dart';
import 'cancha_padel_model.dart';
import 'cancha_padel_repository.dart';
import 'item_pro_shop_venta.dart';
import 'paddle_ids.dart';
import 'reserva_cancha_model.dart';
import 'reserva_cancha_repository.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class ReservaCanchaScreen extends StatefulWidget {
  const ReservaCanchaScreen({super.key});

  @override
  State<ReservaCanchaScreen> createState() => _ReservaCanchaScreenState();
}

class _ReservaCanchaScreenState extends State<ReservaCanchaScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  DateTime _fechaSeleccionada = DateTime.now();
  String? _canchaSeleccionada;
  // 🕐 Media hora real: antes la grilla sólo ofrecía horas enteras y no
  // había forma de elegir duración (siempre 1 hora fija) — ver
  // paddle_ids.dart.
  double? _horaInicioSeleccionada;
  double _duracionHoras = 1;

  bool _cargando = false;

  // 🎾 Tarifas por segmento de duración (1h / 1:30h / 2h / 3h): reemplaza el
  // viejo precio lineal por hora. Esta pantalla es siempre de socio (reserva
  // self-service desde la app), así que solo se usa la columna 'socio'.
  Map<String, Map<String, double>> _preciosPorDuracionRef = {
    '1.0': {'socio': 4500.0},
    '1.5': {'socio': 6750.0},
    '2.0': {'socio': 9000.0},
    '3.0': {'socio': 13500.0},
  };
  int _horaInicioCargaLuz = 20;
  double _plusLuzAnexo = 1500.0;
  int _horaApertura = 8;
  int _horaCierre = 23;

  List<String> _canchasActivas = [];
  List<CanchaPadelModel> _canchasPadel = [];
  Map<String, dynamic>? _datosSocio;
  String? _socioDocId;

  CanchaPadelModel? _canchaPadelDe(String nombre) {
    for (final c in _canchasPadel) {
      if (c.nombre == nombre) return c;
    }
    return null;
  }

  double _precioSegmentoParaCancha(String cancha, double duracion) {
    final c = _canchaPadelDe(cancha);
    final clave = claveSegmentoDuracion(duracion);
    final porCancha = c?.preciosPorDuracion[clave]?['socio'];
    if (porCancha != null) return porCancha;
    return _preciosPorDuracionRef[clave]?['socio'] ?? 0.0;
  }

  double _plusLuzTotalParaReserva(
    String cancha,
    double horaInicio,
    double duracion,
  ) {
    final c = _canchaPadelDe(cancha);
    final horaLuz = c?.horaInicioLuz ?? _horaInicioCargaLuz;
    final plusLuz = c?.precioAdicionalLuz ?? _plusLuzAnexo;
    double total = 0.0;
    for (double h = horaInicio; h < horaInicio + duracion - 0.001; h += 0.5) {
      if (h >= horaLuz) total += plusLuz / 2;
    }
    return total;
  }

  // 🛍️ Pro-Shop real (conectado a inventario_general, tipoInventario
  // tipoInventarioProShop). Antes acá ni siquiera había un checkbox para
  // paleta/pelotas (los campos _alquilaPaleta/_alquilaPelotas existían
  // pero nunca se mostraban ni se podían tildar).
  List<InventarioGeneralModel> _productosProShop = [];
  final Map<String, int> _cantidadesProShop = {};

  List<ItemProShopVenta> get _itemsProShopSeleccionados {
    final items = <ItemProShopVenta>[];
    for (final producto in _productosProShop) {
      final cantidad = _cantidadesProShop[producto.id] ?? 0;
      if (cantidad > 0) {
        items.add(
          ItemProShopVenta(
            productoId: producto.id,
            nombre: producto.nombre,
            cantidad: cantidad,
            precioUnitario: producto.precioVenta,
          ),
        );
      }
    }
    return items;
  }

  double get _totalProShopSeleccionado =>
      _itemsProShopSeleccionados.fold(0.0, (acc, i) => acc + i.subtotal);

  Future<void> _cargarProductosProShop() async {
    final snap = await _firestore
        .collection('inventario_general')
        .where('tipoInventario', isEqualTo: tipoInventarioProShop)
        .where('disponible', isEqualTo: true)
        .get();
    if (!mounted) return;
    setState(() {
      // 🏷️ Sólo Pro-Shop tageado para Pádel (o 'General') — el resto
      // (ej. antiparras de natación) sigue vendible desde Caja, pero no
      // aparece mezclado en este picker rápido de la reserva de pádel.
      _productosProShop = snap.docs
          .map(InventarioGeneralModel.fromFirestore)
          .where(
            (p) => p.deporteProShop == 'Pádel' || p.deporteProShop == 'General',
          )
          .toList();
    });
  }

  // 🚨 Antes el stream se armaba de nuevo (nueva instancia de Stream) en
  // CADA build(), incluyendo los que dispara elegir una cancha u horario —
  // StreamBuilder detecta el cambio de identidad del stream y cancela/
  // resuscribe el listener de Firestore aunque la consulta real (mismo día)
  // no haya cambiado. Ahora se cachea y sólo se reconstruye cuando cambia
  // la fecha seleccionada.
  late Stream<QuerySnapshot> _reservasDelDiaStream;

  @override
  void initState() {
    super.initState();
    _reservasDelDiaStream = _streamReservasDelDia(_fechaSeleccionada);
    _cargarAjustesGlobales();
    _cargarProductosProShop();
  }

  Stream<QuerySnapshot> _streamReservasDelDia(DateTime fecha) {
    final inicioDia = DateTime(fecha.year, fecha.month, fecha.day);
    return _firestore
        .collection('reservas_canchas')
        .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicioDia))
        .where(
          'fecha',
          isLessThan: Timestamp.fromDate(inicioDia.add(const Duration(days: 1))),
        )
        .snapshots();
  }

  Future<void> _cargarAjustesGlobales() async {
    setState(() => _cargando = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // 🚨 El id del documento 'socios/{id}' NO es el uid de Auth — son
        // altas migradas/creadas por el admin con id propio, vinculadas
        // recién después vía el campo 'usuarioUid'. Buscar por
        // .doc(user.uid) directo nunca encontraba el documento real de un
        // socio migrado, dejaba _datosSocio null (nombre quedaba "Socio
        // Mobile") y, peor, socioId se guardaba como el uid de Auth: la
        // regla de creación de 'reservas_canchas' busca
        // socios/{socioId}.usuarioUid, así que con el uid de Auth ahí
        // jamás matcheaba y el alta se rechazaba por permisos.
        final querySocio = await _firestore
            .collection('socios')
            .where('usuarioUid', isEqualTo: user.uid)
            .limit(1)
            .get();
        if (querySocio.docs.isNotEmpty) {
          _socioDocId = querySocio.docs.first.id;
          _datosSocio = querySocio.docs.first.data();
        }
      }

      final docAjustes = await _firestore
          .collection('configuraciones_paddle')
          .doc('ajustes_globales')
          .get();
      if (docAjustes.exists && docAjustes.data() != null) {
        final d = docAjustes.data()!;
        final rawPrecios = d['precios_por_duracion'] as Map<String, dynamic>?;
        if (rawPrecios != null) {
          final nuevo = <String, Map<String, double>>{};
          rawPrecios.forEach((segmento, valores) {
            if (valores is Map) {
              nuevo[segmento] = {
                'socio': (valores['socio'] as num?)?.toDouble() ?? 0.0,
              };
            }
          });
          if (nuevo.isNotEmpty) _preciosPorDuracionRef = nuevo;
        }
        _horaInicioCargaLuz = (d['hora_inicio_luz'] as num?)?.toInt() ?? 20;
        _plusLuzAnexo =
            (d['precio_adicional_luz'] as num?)?.toDouble() ?? 1500.0;
        _horaApertura = (d['hora_apertura'] as num?)?.toInt() ?? 8;
        _horaCierre = (d['hora_cierre'] as num?)?.toInt() ?? 23;
      }

      // 🎾 Canchas dinámicas (canchas_padel, Fase 1): antes esta pantalla
      // leía la misma lista plana legacy que canchas_page.dart, así que una
      // cancha nueva cargada desde el ABM nunca aparecía acá.
      _canchasPadel = await obtenerCanchasPadel(_firestore);
      _canchasActivas = await obtenerNombresCanchasActivas(_firestore);

      if (_canchasActivas.isNotEmpty) {
        _canchaSeleccionada = _canchasActivas.first;
      }
    } catch (e) {
      _snack('Error al cargar configuración: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  double get totalCalculado {
    if (_horaInicioSeleccionada == null || _canchaSeleccionada == null) {
      return 0.0;
    }
    final base = _precioSegmentoParaCancha(_canchaSeleccionada!, _duracionHoras);
    final luz = _plusLuzTotalParaReserva(
      _canchaSeleccionada!,
      _horaInicioSeleccionada!,
      _duracionHoras,
    );
    return base + luz + _totalProShopSeleccionado;
  }

  Future<void> _confirmarReserva() async {
    if (_canchaSeleccionada == null || _horaInicioSeleccionada == null) {
      _snack('Seleccioná cancha y horario.', Colors.orange);
      return;
    }
    if (_socioDocId == null) {
      _snack(
        'No encontramos tu ficha de socio. Contactá a administración.',
        Colors.red,
      );
      return;
    }

    setState(() => _cargando = true);

    final reservaId = idReservaCancha(
      fecha: _fechaSeleccionada,
      cancha: _canchaSeleccionada!,
      horaInicio: _horaInicioSeleccionada!,
      duracionHoras: _duracionHoras,
    );

    final String nombreSocio = _datosSocio != null
        ? '${_datosSocio!['nombre'] ?? ''} ${_datosSocio!['apellido'] ?? ''}'
              .trim()
        : 'Socio Mobile';

    final nuevaReserva = ReservaCanchaModel(
      id: reservaId,
      cancha: _canchaSeleccionada!,
      nombreCliente: nombreSocio,
      socioId: _socioDocId,
      fecha: _fechaSeleccionada,
      horaInicio: _horaInicioSeleccionada!,
      duracionHoras: _duracionHoras,
      precio: totalCalculado,
      metodoPago: 'Cuenta Corriente',
      itemsProShop: _itemsProShopSeleccionados,
    );

    try {
      // 🚨 Antes chequeaba solapamiento con un `get()` y recién después
      // escribía la reserva aparte (TOCTOU) — ver reserva_cancha_repository.dart.
      try {
        await reservarCanchaAtomica(
          firestore: _firestore,
          reserva: nuevaReserva,
        );
      } on HorarioOcupadoException {
        _snack('¡El horario ya fue reservado!', Colors.red);
        return;
      } on StockInsuficienteException catch (e) {
        _snack('$e', Colors.red);
        return;
      }

      if (FirebaseAuth.instance.currentUser != null) {
        // 🚨 'es_producto_fisico': false en los ítems de Pro-Shop a
        // propósito: el stock ya se descontó atómicamente al crear la
        // reserva (reservarCanchaAtomica); si acá fuera 'true', caja lo
        // volvería a descontar al cobrar esta venta pendiente.
        await _firestore.collection('ventas_pendientes').add({
          'socio_id': FirebaseAuth.instance.currentUser!.uid,
          'nombre_socio': nombreSocio,
          'origen':
              'Reserva App - $_canchaSeleccionada (${formatHoraPadel(_horaInicioSeleccionada!)} hs)',
          'fecha_creacion': FieldValue.serverTimestamp(),
          'estado': 'Pendiente',
          'items': [
            {
              'id': 'servicio_cancha_paddle',
              'nombre':
                  'Alquiler $_canchaSeleccionada (${formatHoraPadel(_horaInicioSeleccionada!)} hs)',
              'precio': totalCalculado - _totalProShopSeleccionado,
              'cantidad': 1,
              'es_producto_fisico': false,
            },
            for (final item in _itemsProShopSeleccionados)
              {
                'id': item.productoId,
                'nombre': '${item.nombre} (x${item.cantidad})',
                'precio': item.subtotal,
                'cantidad': item.cantidad,
                'es_producto_fisico': false,
              },
          ],
        });
      }

      final String? telefono = _datosSocio?['telefono'];
      if (telefono != null && telefono.isNotEmpty) {
        await _enviarConfirmacionReserva(
          telefono: telefono,
          nombreSocio: nombreSocio,
          cancha: _canchaSeleccionada!,
          fecha: _fechaSeleccionada,
          horaInicio: _horaInicioSeleccionada!,
          duracion: _duracionHoras,
        );
      }

      _snack('¡Reserva confirmada!', Colors.green);
      setState(() {
        _horaInicioSeleccionada = null;
        _cantidadesProShop.clear();
      });
    } catch (e) {
      _snack('Error al reservar: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// 🚨 Antes disparaba el HTTP directo a Render, que exige un ID token de
  /// admin — un socio nunca lo tiene, así que esta confirmación fallaba
  /// siempre en silencio (401). Ahora pasa por la Cloud Function
  /// 'notificarWhatsappSocio', que valida que quien llama es un socio real
  /// y manda el mensaje a SU PROPIO teléfono ya registrado (nunca a uno
  /// arbitrario), "prestando" un token de admin del lado del servidor.
  Future<void> _enviarConfirmacionReserva({
    required String telefono,
    required String nombreSocio,
    required String cancha,
    required DateTime fecha,
    required double horaInicio,
    required double duracion,
  }) async {
    final String fechaFormateada =
        "${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}";
    final String horaInicioStr = formatHoraPadel(horaInicio);
    final String horaFinStr = formatHoraPadel(horaInicio + duracion);

    final mensaje =
        '''
🎾 *¡RESERVA CONFIRMADA - CLUB AQUA & PADDLE!*

Hola *$nombreSocio*, confirmamos tu turno de pádel:

📍 *Cancha:* $cancha
📅 *Fecha:* $fechaFormateada
⏰ *Horario:* De $horaInicioStr a $horaFinStr hs ($duracion hr/s)

¡Te esperamos en el club! Por favor, recordá avisar con anticipación en caso de requerir cancelación.
''';

    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'notificarWhatsappSocio',
      );
      final resp = await callable.call({
        'tipo': 'notificar_propio',
        'mensaje': mensaje,
      });
      if (resp.data['success'] != true) {
        debugPrint('⚠️ WhatsApp no enviado: ${resp.data['error']}');
      }
    } catch (e) {
      debugPrint('⚠️ Error al enviar mensaje por WhatsApp: $e');
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  static const List<String> _nombresDias = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  // 🔁 TURNO FIJO SEMANAL: muestra el turno fijo activo del socio (si
  // tiene uno) con opción de cancelarlo, y reusa la cancha/horario/fecha
  // ya elegidos arriba para armar uno nuevo — no hace falta un formulario
  // aparte, la fecha elegida define el día de la semana que se repite.
  Widget _buildTurnoFijoActivo() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('turnos_recurrentes_canchas')
          .where('socioId', isEqualTo: _socioDocId)
          .where('activo', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }
        final doc = snapshot.data!.docs.first;
        final data = doc.data() as Map<String, dynamic>;
        final String dia =
            _nombresDias[((data['diaSemana'] as num?)?.toInt() ?? 1) - 1];
        return Container(
          width: double.infinity,
          color: OquaColors.mint,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.event_repeat_rounded, color: OquaColors.petrol),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Turno fijo: $dia '
                  '${formatHoraPadel(((data['horaInicio'] as num?)?.toDouble()) ?? 0)}hs '
                  '- ${data['cancha']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => _cancelarTurnoFijo(doc.id),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _cancelarTurnoFijo(String turnoId) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => OquaDialog(
        title: const Text('¿Cancelar turno fijo?'),
        content: const Text(
          'Se van a liberar las semanas futuras que todavía no pasaron.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await FirebaseFunctions.instance
          .httpsCallable('cancelarTurnoRecurrenteCancha')
          .call({'turnoId': turnoId});
      if (mounted) _snack('Turno fijo cancelado.', Colors.orange);
    } catch (e) {
      if (mounted) _snack('No se pudo cancelar: $e', Colors.red);
    }
  }

  Future<void> _hacerTurnoFijo() async {
    if (_canchaSeleccionada == null || _horaInicioSeleccionada == null) {
      _snack('Elegí cancha y horario primero.', Colors.orange);
      return;
    }
    final String dia = _nombresDias[_fechaSeleccionada.weekday - 1];
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => OquaDialog(
        title: const Text('¿Hacer turno fijo?'),
        content: Text(
          'Vas a reservar todos los $dia a las '
          '${formatHoraPadel(_horaInicioSeleccionada!)}hs en $_canchaSeleccionada, '
          'automáticamente, hasta que lo canceles.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _cargando = true);
    try {
      final resp = await FirebaseFunctions.instance
          .httpsCallable('crearTurnoRecurrenteCanchaSocio')
          .call({
            'cancha': _canchaSeleccionada,
            'diaSemana': _fechaSeleccionada.weekday,
            'horaInicio': _horaInicioSeleccionada,
            'duracionHoras': _duracionHoras,
          });
      if (!mounted) return;
      if (resp.data['success'] == true) {
        _snack('¡Turno fijo creado!', Colors.green);
      } else {
        _snack(
          resp.data['error'] ?? 'No se pudo crear el turno fijo.',
          Colors.red,
        );
      }
    } catch (e) {
      if (mounted) _snack('Error: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fechaIdStr = fechaIdStrCancha(_fechaSeleccionada);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reservar Cancha'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_socioDocId != null) _buildTurnoFijoActivo(),
                Container(
                  padding: const EdgeInsets.all(16),
                  color: OquaColors.surface,
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        value: _canchaSeleccionada,
                        decoration: const InputDecoration(
                          labelText: 'Cancha',
                          border: OutlineInputBorder(),
                        ),
                        items: _canchasActivas
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                        onChanged: (val) => setState(() {
                          _canchaSeleccionada = val;
                          _horaInicioSeleccionada = null;
                        }),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Fecha: ${_fechaSeleccionada.day}/${_fechaSeleccionada.month}/${_fechaSeleccionada.year}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: OquaColors.textPrimary,
                            ),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.calendar_month),
                            label: const Text('Cambiar'),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _fechaSeleccionada,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 14),
                                ),
                              );
                              if (picked != null) {
                                setState(() {
                                  _fechaSeleccionada = picked;
                                  _horaInicioSeleccionada = null;
                                  _reservasDelDiaStream = _streamReservasDelDia(
                                    picked,
                                  );
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: _reservasDelDiaStream,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final mapaReservas = {
                        for (var doc in snapshot.data!.docs)
                          doc.id: ReservaCanchaModel.fromFirestore(
                            doc.id,
                            doc.data() as Map<String, dynamic>,
                          ),
                      };

                      return GridView.builder(
                        padding: const EdgeInsets.all(10),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 100,
                              childAspectRatio: 1.3,
                              crossAxisSpacing: 6,
                              mainAxisSpacing: 6,
                            ),
                        // 🕐 Media hora real: una celda cada 30 minutos (antes
                        // una celda por hora completa) para que una reserva
                        // de 1.5h deje realmente libre la media hora
                        // sobrante.
                        itemCount: (_horaCierre - _horaApertura) * 2,
                        itemBuilder: (context, index) {
                          final hora = _horaApertura + index * 0.5;
                          bool ocupado = false;

                          mapaReservas.forEach((id, r) {
                            final fId = fechaIdStrCancha(r.fecha);
                            if (fId == fechaIdStr &&
                                r.cancha == _canchaSeleccionada) {
                              if (hora >= r.horaInicio &&
                                  hora < (r.horaInicio + r.duracionHoras - 0.001)) {
                                ocupado = true;
                              }
                            }
                          });

                          final esSeleccionado =
                              _horaInicioSeleccionada == hora;

                          return InkWell(
                            onTap: ocupado
                                ? null
                                : () => setState(
                                    () => _horaInicioSeleccionada = hora,
                                  ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: ocupado
                                    ? OquaColors.dangerSoft
                                    : (esSeleccionado
                                          ? OquaColors.mint
                                          : OquaColors.successSoft),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: ocupado
                                      ? OquaColors.danger.withValues(alpha: 0.35)
                                      : (esSeleccionado
                                            ? OquaColors.aqua
                                            : OquaColors.success.withValues(
                                                alpha: 0.35,
                                              )),
                                  width: esSeleccionado ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${formatHoraPadel(hora)} hs',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: esSeleccionado
                                          ? OquaColors.petrol
                                          : (ocupado
                                                ? OquaColors.danger
                                                : OquaColors.success),
                                    ),
                                  ),
                                  Text(
                                    ocupado
                                        ? 'Ocupado'
                                        : (esSeleccionado
                                              ? 'Elegido'
                                              : 'Libre'),
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: esSeleccionado
                                          ? OquaColors.textPrimary
                                          : OquaColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                if (_productosProShop.isNotEmpty)
                  Container(
                    color: OquaColors.surface,
                    child: ExpansionTile(
                      title: Text(
                        _itemsProShopSeleccionados.isEmpty
                            ? 'Pro-Shop (paletas, pelotas) — opcional'
                            : 'Pro-Shop: +\$${_totalProShopSeleccionado.toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 13),
                      ),
                      children: _productosProShop.map((producto) {
                        final cantidad = _cantidadesProShop[producto.id] ?? 0;
                        final sinStock = producto.stockActual <= 0;
                        return ListTile(
                          dense: true,
                          title: Text(
                            '${producto.nombre} (\$${producto.precioVenta.toStringAsFixed(0)} c/u)',
                            style: TextStyle(
                              fontSize: 13,
                              color: sinStock
                                  ? OquaColors.textSecondary
                                  : OquaColors.textPrimary,
                            ),
                          ),
                          subtitle: Text('Stock: ${producto.stockActual}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: cantidad > 0
                                    ? () => setState(
                                        () => _cantidadesProShop[producto
                                                .id] =
                                            cantidad - 1,
                                      )
                                    : null,
                              ),
                              Text('$cantidad'),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed:
                                    (!sinStock &&
                                        cantidad < producto.stockActual)
                                    ? () => setState(
                                        () => _cantidadesProShop[producto
                                                .id] =
                                            cantidad + 1,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.all(16),
                  color: OquaColors.surface,
                  child: Column(
                    children: [
                      DropdownButtonFormField<double>(
                        initialValue: _duracionHoras,
                        decoration: const InputDecoration(
                          labelText: 'Duración',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('1 Hora')),
                          DropdownMenuItem(
                            value: 1.5,
                            child: Text('1 Hora y Media'),
                          ),
                          DropdownMenuItem(value: 2, child: Text('2 Horas')),
                          DropdownMenuItem(value: 3, child: Text('3 Horas')),
                        ],
                        onChanged: (val) =>
                            setState(() => _duracionHoras = val ?? 1),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: OquaColors.textPrimary,
                            ),
                          ),
                          Text(
                            '\$${totalCalculado.toStringAsFixed(0)} ARS',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: OquaColors.success,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      OquaButton(
                        label: 'Confirmar Reserva',
                        onPressed: _horaInicioSeleccionada == null
                            ? null
                            : _confirmarReserva,
                      ),
                      const SizedBox(height: 8),
                      OquaButton(
                        label: 'Hacer turno fijo semanal',
                        icon: Icons.event_repeat_rounded,
                        outlined: true,
                        onPressed: _horaInicioSeleccionada == null
                            ? null
                            : _hacerTurnoFijo,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
