import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class LiquidacionesProfesoresPage extends StatefulWidget {
  const LiquidacionesProfesoresPage({super.key});

  @override
  State<LiquidacionesProfesoresPage> createState() =>
      _LiquidacionesProfesoresPageState();
}

class _LiquidacionesProfesoresPageState
    extends State<LiquidacionesProfesoresPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String? _profesorFiltroId;

  // 💸 Antes esto eran 3 niveles de StreamBuilder anidados: tarifas →
  // profesores → y, DENTRO del itemBuilder de cada profesor, un listener en
  // vivo más sobre 'registro_horas_profes' — es decir, un listener nuevo
  // por cada profesor en la nómina, todos re-facturándose mientras esta
  // pantalla (un reporte administrativo que se abre, se mira y se cierra)
  // quedara montada. Ahora son 3 lecturas puntuales en paralelo (una sola
  // consulta de horas pendientes para TODOS los profesores, agrupada en
  // memoria) que se piden una vez al entrar y se refrescan solas después
  // de emitir una liquidación.
  Future<List<dynamic>>? _consolidadoFuture;

  void _cargarConsolidado() {
    _consolidadoFuture = Future.wait([
      _firestore.collection('tarifas_honorarios_profes').get(),
      _firestore.collection('profesores').get(),
      _firestore
          .collection('registro_horas_profes')
          .where('liquidado', isEqualTo: false)
          .get(),
      // 🎯 Staff Club: % de comisión configurable por actividad (ver
      // configuracion_page.dart → "Actividades de Staff").
      _firestore.collection('configuracion').doc('actividades_staff').get(),
    ]);
  }

  // Si una actividad no está cargada en actividades_staff (todavía no
  // migrada a la config nueva), se liquida al 100% para no romper
  // liquidaciones existentes.
  double _porcentajeComisionPara(
    DocumentSnapshot docActividades,
    String actividad,
  ) {
    final data = docActividades.data() as Map<String, dynamic>?;
    final lista = List<dynamic>.from(data?['actividades'] ?? []);
    for (final a in lista) {
      final nombre = (a as Map)['nombre']?.toString() ?? '';
      if (nombre.toLowerCase() == actividad.toLowerCase()) {
        return (a['porcentajeComision'] as num?)?.toDouble() ?? 100.0;
      }
    }
    return 100.0;
  }

  @override
  void initState() {
    super.initState();
    _cargarConsolidado();
  }

  // 📝 DIÁLOGO PARA REGISTRAR/ACTUALIZAR ESQUEMA DE TARIFAS CON ACTIVIDADES CONFIGURADAS
  void _mostrarDialogoConfiguracionTarifa({
    String? profesorId,
    String? profesorNombre,
    String? actividadActual,
    double? montoActual,
  }) async {
    List<String> actividadesDisponibles = ['Guardavidas', 'Natatorio', 'Pádel'];

    try {
      // 🎯 Staff Club: lista unificada de actividades (deportes + roles como
      // Guardavidas/Maestranza/Administración/Coordinación). Si todavía no
      // se cargó (actividades_staff vacío), cae a la vieja lista de
      // deportes.
      final docActividades = await _firestore
          .collection('configuracion')
          .doc('actividades_staff')
          .get();
      final List<dynamic> listaActividades =
          docActividades.data()?['actividades'] ?? [];
      if (listaActividades.isNotEmpty) {
        actividadesDisponibles = listaActividades
            .map((a) => (a as Map)['nombre']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .toList();
      } else {
        final docDeportes = await _firestore
            .collection('configuracion')
            .doc('deportes')
            .get();
        if (docDeportes.exists && docDeportes.data() != null) {
          final List<dynamic> listaRaw = docDeportes.data()!['lista'] ?? [];
          if (listaRaw.isNotEmpty) {
            actividadesDisponibles = List<String>.from(listaRaw);
          }
        }
      }
    } catch (_) {}

    if (!actividadesDisponibles.contains('Guardavidas')) {
      actividadesDisponibles.insert(0, 'Guardavidas');
    }

    String actividadSeleccionada =
        (actividadActual != null &&
            actividadesDisponibles.contains(actividadActual))
        ? actividadActual
        : actividadesDisponibles.first;

    final valorHoraCtrl = TextEditingController(
      text: montoActual != null ? montoActual.toStringAsFixed(0) : '8000',
    );
    DateTime fechaVigencia = DateTime.now();

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => OquaDialog(
          title: Row(
            children: [
              const Icon(Icons.history_edu, color: OquaColors.petrol),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  profesorId == null
                      ? 'Nueva Tarifa General por Actividad'
                      : 'Nueva Tarifa para $profesorNombre',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: actividadSeleccionada,
                  decoration: const InputDecoration(
                    labelText: 'Actividad / Función',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.sports_rounded),
                  ),
                  items: actividadesDisponibles
                      .map(
                        (act) => DropdownMenuItem(value: act, child: Text(act)),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() => actividadSeleccionada = val);
                    }
                  },
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: valorHoraCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Valor Hora (\$ ARS)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  title: const Text('Inicio de Vigencia de la Tarifa'),
                  subtitle: Text(
                    DateFormat('dd/MM/yyyy').format(fechaVigencia),
                  ),
                  trailing: const Icon(Icons.calendar_month),
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: OquaColors.surfaceBorder),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: fechaVigencia,
                      firstDate: DateTime(2023),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setModalState(() => fechaVigencia = picked);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () async {
                final double nuevoMonto =
                    double.tryParse(valorHoraCtrl.text) ?? 0.0;

                if (nuevoMonto <= 0) return;

                await _firestore.collection('tarifas_honorarios_profes').add({
                  'profesorId': profesorId ?? 'GENERAL',
                  'profesorNombre': profesorNombre ?? 'Tarifa Base General',
                  'actividad': actividadSeleccionada,
                  'valorHora': nuevoMonto,
                  'fechaInicioVigencia': Timestamp.fromDate(fechaVigencia),
                  'fechaRegistro': DateTime.now(),
                });

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        '✅ Esquema tarifario asentado en histórico.',
                      ),
                      backgroundColor: OquaColors.aqua,
                    ),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text(
                'Guardar Vigencia',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 🔍 BUSCADOR DE TARIFA CORRESPONDIENTE SEGÚN LA FECHA DE LA HORA TRABAJADA
  double _obtenerTarifaVigenteParaHora({
    required List<DocumentSnapshot> listaTarifas,
    required String profesorId,
    required String actividad,
    required DateTime fechaHoraTrabajada,
  }) {
    double tarifaCalculada = 0.0;
    DateTime? ultimaFechaCoincidente;

    for (var doc in listaTarifas) {
      final data = doc.data() as Map<String, dynamic>;
      final String pId = data['profesorId'] ?? 'GENERAL';
      final String act = data['actividad'] ?? '';
      final double monto = (data['valorHora'] as num?)?.toDouble() ?? 0.0;
      final DateTime vigencia = (data['fechaInicioVigencia'] as Timestamp)
          .toDate();

      bool esEspecificoProfe = (pId == profesorId);
      bool esGeneral = (pId == 'GENERAL');

      if ((esEspecificoProfe || esGeneral) &&
          act.toLowerCase() == actividad.toLowerCase() &&
          !fechaHoraTrabajada.isBefore(vigencia)) {
        if (ultimaFechaCoincidente == null ||
            vigencia.isAfter(ultimaFechaCoincidente)) {
          ultimaFechaCoincidente = vigencia;
          tarifaCalculada = monto;
        }
      }
    }

    return tarifaCalculada;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(
        title: const Text('Liquidación de Profesores & Cuadro Tarifario'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_chart_rounded),
            tooltip: 'Añadir Nueva Vigencia de Tarifa',
            onPressed: () => _mostrarDialogoConfiguracionTarifa(),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 📱 Por debajo de este ancho el histórico de tarifas y el
          // consolidado de horas no entran lado a lado (era un Row fijo
          // flex:2/flex:3): se apilan en una columna con scroll. Ambos paneles
          // tienen adentro listas que se expanden, así que fuera del Row
          // original necesitan una altura acotada para tener límite vertical.
          final bool esMovil = constraints.maxWidth < 700;

          if (esMovil) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 420, child: _buildHistoricoTarifas()),
                  const SizedBox(height: 16),
                  SizedBox(height: 450, child: _buildConsolidadoHoras()),
                ],
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 📊 SECCIÓN IZQUIERDA: HISTÓRICO DE TARIFAS POR ACTIVIDAD
                Expanded(flex: 2, child: _buildHistoricoTarifas()),
                const SizedBox(width: 24),

                // 💰 SECCIÓN DERECHA: CONSOLIDADO DE HORAS A LIQUIDAR
                Expanded(flex: 3, child: _buildConsolidadoHoras()),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistoricoTarifas() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: OquaColors.surfaceBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Histórico de Tarifas & Vigencias',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: OquaColors.textPrimary,
                  ),
                ),
                OquaButton(
                  label: 'Asignar Tarifa',
                  icon: Icons.add,
                  expand: false,
                  onPressed: () => _mostrarDialogoConfiguracionTarifa(),
                ),
              ],
            ),
            const Divider(height: 20),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _firestore
                    .collection('tarifas_honorarios_profes')
                    .orderBy('fechaInicioVigencia', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs;
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text(
                        'Sin tarifas registradas. Creá una tarifa por actividad.',
                        style: TextStyle(color: OquaColors.textSecondary),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemCount: docs.length,
                    itemBuilder: (context, i) {
                      final data = docs[i].data() as Map<String, dynamic>;
                      final DateTime vigencia =
                          (data['fechaInicioVigencia'] as Timestamp).toDate();
                      final double valor =
                          (data['valorHora'] as num?)?.toDouble() ?? 0.0;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: OquaColors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: OquaColors.surfaceBorder),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${data['actividad']} (${data['profesorNombre']})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: OquaColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Vigencia desde: ${DateFormat('dd/MM/yyyy').format(vigencia)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: OquaColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '\$${valor.toStringAsFixed(2)} / hora',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: OquaColors.success,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsolidadoHoras() {
    return FutureBuilder<List<dynamic>>(
      future: _consolidadoFuture,
      builder: (context, snapConsolidado) {
        if (!snapConsolidado.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final listaTarifas = (snapConsolidado.data![0] as QuerySnapshot).docs;
        final profes = (snapConsolidado.data![1] as QuerySnapshot).docs;
        final horasPendientes = (snapConsolidado.data![2] as QuerySnapshot).docs;
        final docActividades = snapConsolidado.data![3] as DocumentSnapshot;

        // Agrupado una sola vez en memoria en vez de una consulta en vivo
        // por profesor.
        final Map<String, List<QueryDocumentSnapshot>> horasPorProfesor = {};
        for (var hDoc in horasPendientes) {
          final String? pIdHora = (hDoc.data() as Map<String, dynamic>)['profesorId'];
          if (pIdHora == null) continue;
          (horasPorProfesor[pIdHora] ??= []).add(hDoc);
        }

        return ListView.builder(
          itemCount: profes.length,
          itemBuilder: (context, idx) {
            final pData = profes[idx].data() as Map<String, dynamic>;
            final String pId = profes[idx].id;
            final String pNombre = pData['nombre'] ?? 'Profesor';
            final List<QueryDocumentSnapshot> horasDelProfesor =
                horasPorProfesor[pId] ?? [];

            Map<String, double> totalHorasPorActividad = {};
            Map<String, double> totalMontoPorActividad = {};
            double acumuladoGeneralARS = 0.0;

            for (var hDoc in horasDelProfesor) {
              final hData = hDoc.data() as Map<String, dynamic>;
              final double cantHoras =
                  (hData['cantidadHoras'] as num?)?.toDouble() ?? 0.0;
              final String actividad =
                  hData['actividad'] ?? hData['funcion'] ?? 'Natatorio';
              final DateTime fechaHora = (hData['fecha'] as Timestamp).toDate();

              final double tarifaAplicable = _obtenerTarifaVigenteParaHora(
                listaTarifas: listaTarifas,
                profesorId: pId,
                actividad: actividad,
                fechaHoraTrabajada: fechaHora,
              );

              final double porcentajeComision = _porcentajeComisionPara(
                docActividades,
                actividad,
              );
              final double subtotalARS =
                  cantHoras * tarifaAplicable * (porcentajeComision / 100);

              totalHorasPorActividad[actividad] =
                  (totalHorasPorActividad[actividad] ?? 0) + cantHoras;
              totalMontoPorActividad[actividad] =
                  (totalMontoPorActividad[actividad] ?? 0) + subtotalARS;
              acumuladoGeneralARS += subtotalARS;
            }

            return Card(
              margin: const EdgeInsets.only(bottom: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: ExpansionTile(
                leading: const CircleAvatar(
                  backgroundColor: OquaColors.petrol,
                  child: Icon(Icons.person, color: Colors.white),
                ),
                title: Text(
                  pNombre,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: OquaColors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Actividades pendientes: ${totalHorasPorActividad.length}',
                  style: const TextStyle(color: OquaColors.textSecondary),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '\$${acumuladoGeneralARS.toStringAsFixed(2)} ARS',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: OquaColors.success,
                      ),
                    ),
                    const Text(
                      'A Liquidar',
                      style: TextStyle(fontSize: 11, color: OquaColors.textSecondary),
                    ),
                  ],
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...totalHorasPorActividad.entries.map((entry) {
                          final act = entry.key;
                          final horas = entry.value;
                          final monto = totalMontoPorActividad[act] ?? 0.0;

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '• $act: ${horas.toStringAsFixed(1)} hs',
                                  style: const TextStyle(color: OquaColors.textPrimary),
                                ),
                                Text(
                                  '\$${monto.toStringAsFixed(2)} ARS',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: OquaColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            OquaButton(
                              label: 'Tarifa Específica',
                              icon: Icons.add,
                              outlined: true,
                              expand: false,
                              onPressed: () => _mostrarDialogoConfiguracionTarifa(
                                profesorId: pId,
                                profesorNombre: pNombre,
                              ),
                            ),
                            OquaButton(
                              label: 'Cerrar y Emitir Liquidación',
                              icon: Icons.check_circle_outline,
                              expand: false,
                              accentColor: OquaColors.success,
                              onPressed: acumuladoGeneralARS <= 0
                                  ? null
                                  : () async {
                                      final batch = _firestore.batch();
                                      for (var doc in horasDelProfesor) {
                                        batch.update(doc.reference, {
                                          'liquidado': true,
                                          'fechaLiquidacion': DateTime.now(),
                                        });
                                      }
                                      await batch.commit();
                                      _cargarConsolidado();

                                      if (context.mounted) {
                                        setState(() {});
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              '✅ Liquidación registrada para $pNombre',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
