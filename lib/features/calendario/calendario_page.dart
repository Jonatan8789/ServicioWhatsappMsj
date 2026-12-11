import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';
import '../paddle/clase_padel_model.dart';
import '../profesores/profesor_model.dart';
import 'calendario_repository.dart';
import 'clase_cronograma_model.dart';
import 'evento_calendario_model.dart';

/// Calendario mensual unificado: para un día concreto muestra qué profesor
/// da cada clase (pádel + cronograma de natación/otras actividades),
/// permite cargar una suplencia puntual o cancelar esa clase sin tocar la
/// regla recurrente, y anotar eventos especiales/reuniones sueltos.
///
/// Ninguna de las 3 colecciones que lee (`clases_padel`, `clases_cronograma`,
/// `eventos_calendario`) requiere `intl`/locale: esta app nunca llama
/// `initializeDateFormatting()`, así que los nombres de mes/día se arman a
/// mano (mismo criterio que `profesor_dashboard_page.dart`).
class CalendarioPage extends StatefulWidget {
  // 🧪 Overrides sólo para tests (fake_cloud_firestore, sin login real) —
  // en producción siempre quedan null y se usan los singletons reales.
  final FirebaseFirestore? firestoreOverride;
  final String? uidActualOverride;

  const CalendarioPage({
    super.key,
    this.firestoreOverride,
    this.uidActualOverride,
  });

  @override
  State<CalendarioPage> createState() => _CalendarioPageState();
}

class _CalendarioPageState extends State<CalendarioPage> {
  late final FirebaseFirestore _db =
      widget.firestoreOverride ?? FirebaseFirestore.instance;
  late final CalendarioRepository _repo = CalendarioRepository(firestore: _db);
  late final String _uidActual =
      widget.uidActualOverride ??
      (FirebaseAuth.instance.currentUser?.uid ?? '');

  static const List<String> _nombresMeses = [
    '',
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];
  static const List<String> _nombresDiasCortos = [
    'Lun',
    'Mar',
    'Mié',
    'Jue',
    'Vie',
    'Sáb',
    'Dom',
  ];

  DateTime _diaSeleccionado = DateTime.now();
  DateTime _mesFocus = DateTime.now();
  CalendarFormat _formato = CalendarFormat.month;
  Set<String> _diasConContenido = {};
  bool _sincronizando = false;

  @override
  void initState() {
    super.initState();
    _cargarMarcadoresDelMes(_mesFocus);
  }

  // 🧪 Dispara 'generarOcurrenciasCronogramasManual' (Cloud Function) para
  // materializar de inmediato las ocurrencias de TODOS los cronogramas
  // existentes, sin esperar al cron nocturno — hace falta una sola vez para
  // los cronogramas que ya estaban cargados antes de este deploy (el
  // trigger de creación sólo corre para cronogramas nuevos de acá en más).
  Future<void> _sincronizarCronogramasAhora() async {
    setState(() => _sincronizando = true);
    try {
      final resp = await FirebaseFunctions.instance
          .httpsCallable('generarOcurrenciasCronogramasManual')
          .call();
      await _cargarMarcadoresDelMes(_mesFocus);
      if (!mounted) return;
      if (resp.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ Cronogramas sincronizados — ${resp.data['ocurrenciasCreadas'] ?? 0} clases generadas de ${resp.data['cronogramas'] ?? 0} cronogramas.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: ${resp.data['error'] ?? 'desconocido'}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  String _claveDia(DateTime d) => '${d.year}-${d.month}-${d.day}';
  DateTime _inicioDia(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> _cargarMarcadoresDelMes(DateTime mes) async {
    final inicioMes = DateTime(mes.year, mes.month, 1);
    final finMes = DateTime(mes.year, mes.month + 1, 1);

    final snaps = await Future.wait([
      _db
          .collection('clases_padel')
          .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicioMes))
          .where('fecha', isLessThan: Timestamp.fromDate(finMes))
          .get(),
      _db
          .collection('clases_cronograma')
          .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicioMes))
          .where('fecha', isLessThan: Timestamp.fromDate(finMes))
          .get(),
      _db
          .collection('eventos_calendario')
          .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicioMes))
          .where('fecha', isLessThan: Timestamp.fromDate(finMes))
          .get(),
    ]);

    final dias = <String>{};
    for (final snap in snaps) {
      for (final doc in snap.docs) {
        final fecha = (doc.data()['fecha'] as Timestamp?)?.toDate();
        if (fecha != null) dias.add(_claveDia(fecha));
      }
    }
    if (!mounted) return;
    setState(() => _diasConContenido = dias);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _sincronizando ? null : _sincronizarCronogramasAhora,
                  icon: _sincronizando
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 18),
                  label: Text(
                    _sincronizando
                        ? 'Sincronizando...'
                        : 'Sincronizar cronogramas ahora',
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool esMovil = constraints.maxWidth < 900;
                  final calendario = _buildCalendario();
                  final agenda = _buildAgendaDelDia();

                  if (esMovil) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          calendario,
                          const SizedBox(height: 20),
                          agenda,
                        ],
                      ),
                    );
                  }

                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: calendario),
                        const SizedBox(width: 24),
                        Expanded(flex: 3, child: agenda),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _dialogoNuevoEvento(_diaSeleccionado),
        backgroundColor: OquaColors.aqua,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Evento/Reunión'),
      ),
    );
  }

  Widget _buildCalendario() {
    return OquaCard(
      child: TableCalendar(
        firstDay: DateTime.now().subtract(const Duration(days: 365)),
        lastDay: DateTime.now().add(const Duration(days: 365)),
        focusedDay: _mesFocus,
        selectedDayPredicate: (d) => isSameDay(d, _diaSeleccionado),
        calendarFormat: _formato,
        availableCalendarFormats: const {
          CalendarFormat.month: 'Mes',
          CalendarFormat.twoWeeks: '2 semanas',
          CalendarFormat.week: 'Semana',
        },
        onFormatChanged: (f) => setState(() => _formato = f),
        onDaySelected: (selected, focused) {
          setState(() {
            _diaSeleccionado = selected;
            _mesFocus = focused;
          });
        },
        onPageChanged: (focused) {
          _mesFocus = focused;
          _cargarMarcadoresDelMes(focused);
        },
        eventLoader: (day) =>
            _diasConContenido.contains(_claveDia(day)) ? const [1] : const [],
        headerStyle: HeaderStyle(
          formatButtonVisible: true,
          titleCentered: true,
          titleTextFormatter: (date, locale) =>
              '${_nombresMeses[date.month]} ${date.year}',
        ),
        calendarBuilders: CalendarBuilders(
          dowBuilder: (context, day) => Center(
            child: Text(
              _nombresDiasCortos[day.weekday - 1],
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: OquaColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
        ),
        calendarStyle: CalendarStyle(
          todayDecoration: BoxDecoration(
            color: OquaColors.aqua.withValues(alpha: 0.3),
            shape: BoxShape.circle,
          ),
          selectedDecoration: const BoxDecoration(
            color: OquaColors.aqua,
            shape: BoxShape.circle,
          ),
          markerDecoration: const BoxDecoration(
            color: OquaColors.petrol,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  Widget _buildAgendaDelDia() {
    final dia = _diaSeleccionado;
    return OquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${dia.day}/${dia.month}/${dia.year}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: OquaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          _buildSeccionClases(
            titulo: 'Pádel',
            icono: Icons.sports_tennis_rounded,
            coleccion: 'clases_padel',
          ),
          const SizedBox(height: 20),
          _buildSeccionClases(
            // El cronograma no es sólo natación — un profesor puede tener
            // 'Pádel' (u otro deporte) entre sus especialidades y las
            // clases se agendan igual acá (ver cronogramas_page.dart). El
            // deporte real de cada clase se muestra en el título de su tile.
            titulo: 'Clases de cronograma',
            icono: Icons.schedule_rounded,
            coleccion: 'clases_cronograma',
          ),
          const SizedBox(height: 20),
          _buildSeccionEventos(),
        ],
      ),
    );
  }

  Widget _buildSeccionClases({
    required String titulo,
    required IconData icono,
    required String coleccion,
  }) {
    final inicio = _inicioDia(_diaSeleccionado);
    final fin = inicio.add(const Duration(days: 1));

    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection(coleccion)
          .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
          .where('fecha', isLessThan: Timestamp.fromDate(fin))
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icono, size: 18, color: OquaColors.aqua),
                const SizedBox(width: 8),
                Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: OquaColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!snapshot.hasData)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              )
            else if (docs.isEmpty)
              const Padding(
                padding: EdgeInsets.only(left: 26, bottom: 4),
                child: Text(
                  'Sin clases este día.',
                  style: TextStyle(color: OquaColors.textSecondary),
                ),
              )
            else
              ...docs.map((doc) {
                final data = doc.data() as Map<String, dynamic>;
                if (coleccion == 'clases_padel') {
                  final clase = ClasePadelModel.fromFirestore(doc.id, data);
                  return _buildClaseTile(
                    coleccion: coleccion,
                    docId: doc.id,
                    titulo: '${clase.nombre} — Cancha ${clase.cancha}',
                    subtitulo: '${clase.horaInicio}hs',
                    profesorTitular: clase.profesorNombre,
                    profesorSuplente: clase.profesorSuplenteNombre,
                    suplenteId: clase.profesorSuplenteId,
                    estadoClase: clase.estadoClase,
                  );
                }
                final clase = ClaseCronogramaModel.fromFirestore(doc.id, data);
                return _buildClaseTile(
                  coleccion: coleccion,
                  docId: doc.id,
                  titulo: clase.deporte,
                  subtitulo: clase.idBloqueHorario,
                  profesorTitular: clase.nombreProfesor,
                  profesorSuplente: clase.profesorSuplenteNombre,
                  suplenteId: clase.profesorSuplenteId,
                  estadoClase: clase.estadoClase,
                );
              }),
          ],
        );
      },
    );
  }

  Widget _buildClaseTile({
    required String coleccion,
    required String docId,
    required String titulo,
    required String subtitulo,
    required String profesorTitular,
    String? profesorSuplente,
    String? suplenteId,
    required String estadoClase,
  }) {
    final bool tieneSuplente = suplenteId != null && suplenteId.isNotEmpty;
    final bool cancelada = estadoClase == 'Cancelada';
    final profesorDelDia = profesorSuplente ?? profesorTitular;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: cancelada ? OquaColors.dangerSoft : OquaColors.surfaceMuted,
      child: ListTile(
        dense: true,
        title: Text(
          titulo,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: OquaColors.textPrimary,
            decoration: cancelada ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Text(
          cancelada
              ? 'Cancelada — $subtitulo'
              : tieneSuplente
              ? '$subtitulo · Suplente: $profesorDelDia (titular: $profesorTitular)'
              : '$subtitulo · Profesor: $profesorDelDia',
          style: TextStyle(
            color: tieneSuplente
                ? OquaColors.warning
                : OquaColors.textSecondary,
            fontSize: 12,
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.edit_calendar_rounded, color: OquaColors.aqua),
          tooltip: 'Gestionar esta clase',
          onPressed: () => _dialogoGestionarClase(
            coleccion: coleccion,
            docId: docId,
            profesorTitular: profesorTitular,
            suplenteId: suplenteId,
            suplenteNombre: profesorSuplente,
            estadoClase: estadoClase,
          ),
        ),
      ),
    );
  }

  Widget _buildSeccionEventos() {
    final inicio = _inicioDia(_diaSeleccionado);
    final fin = inicio.add(const Duration(days: 1));

    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('eventos_calendario')
          .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
          .where('fecha', isLessThan: Timestamp.fromDate(fin))
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.event_note_rounded,
                  size: 18,
                  color: OquaColors.aqua,
                ),
                SizedBox(width: 8),
                Text(
                  'Eventos y reuniones',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: OquaColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!snapshot.hasData)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              )
            else if (docs.isEmpty)
              const Padding(
                padding: EdgeInsets.only(left: 26),
                child: Text(
                  'Sin eventos este día.',
                  style: TextStyle(color: OquaColors.textSecondary),
                ),
              )
            else
              ...docs.map((doc) {
                final evento = EventoCalendarioModel.fromFirestore(
                  doc.id,
                  doc.data() as Map<String, dynamic>,
                );
                final horario = [
                  evento.horaInicio,
                  evento.horaFin,
                ].where((h) => h != null && h.isNotEmpty).join(' a ');
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: OquaColors.infoSoft,
                  child: ListTile(
                    dense: true,
                    title: Text(
                      evento.titulo,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: OquaColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      [
                        if (horario.isNotEmpty) horario,
                        if (evento.profesorNombre != null)
                          evento.profesorNombre!,
                        if (evento.descripcion.isNotEmpty) evento.descripcion,
                      ].join(' · '),
                      style: const TextStyle(
                        color: OquaColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: OquaColors.danger,
                      ),
                      onPressed: () => _repo.eliminarEvento(evento.id),
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Future<void> _dialogoGestionarClase({
    required String coleccion,
    required String docId,
    required String profesorTitular,
    String? suplenteId,
    String? suplenteNombre,
    required String estadoClase,
  }) async {
    String? profesorSelId = suplenteId;
    String? profesorSelNombre = suplenteNombre;
    final motivoCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => OquaDialog(
          title: const Text('Gestionar clase del día'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Titular: $profesorTitular',
                style: const TextStyle(color: OquaColors.textSecondary),
              ),
              const SizedBox(height: 16),
              StreamBuilder<QuerySnapshot>(
                stream: _db.collection('profesores').snapshots(),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const CircularProgressIndicator();
                  }
                  final profesores = snap.data!.docs
                      .map(
                        (d) => ProfesorModel.fromFirestore(
                          d.id,
                          d.data() as Map<String, dynamic>,
                        ),
                      )
                      .where((p) => p.activo)
                      .toList();
                  return DropdownButtonFormField<String?>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Profesor suplente',
                      border: OutlineInputBorder(),
                    ),
                    initialValue: profesorSelId,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('— Sin suplente (vuelve el titular) —'),
                      ),
                      ...profesores.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.nombre),
                        ),
                      ),
                    ],
                    onChanged: (val) => setModalState(() {
                      profesorSelId = val;
                      profesorSelNombre = val == null
                          ? null
                          : profesores.firstWhere((p) => p.id == val).nombre;
                    }),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: motivoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Motivo (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              OquaButton(
                label: estadoClase == 'Cancelada'
                    ? 'Reactivar esta clase'
                    : 'Cancelar esta clase',
                outlined: true,
                accentColor: estadoClase == 'Cancelada'
                    ? OquaColors.success
                    : OquaColors.danger,
                icon: estadoClase == 'Cancelada'
                    ? Icons.restart_alt_rounded
                    : Icons.event_busy_rounded,
                onPressed: () async {
                  if (estadoClase == 'Cancelada') {
                    await _repo.reactivar(coleccion, docId);
                  } else {
                    await _repo.marcarCancelada(coleccion, docId);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (profesorSelId == null) {
                  await _repo.revertirSuplente(coleccion, docId);
                } else {
                  await _repo.marcarSuplente(
                    coleccion,
                    docId,
                    suplenteId: profesorSelId!,
                    suplenteNombre: profesorSelNombre!,
                    motivo: motivoCtrl.text.trim().isEmpty
                        ? null
                        : motivoCtrl.text.trim(),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _dialogoNuevoEvento(DateTime dia) async {
    final tituloCtrl = TextEditingController();
    final descripcionCtrl = TextEditingController();
    final horaInicioCtrl = TextEditingController();
    final horaFinCtrl = TextEditingController();
    String? profesorSelId;
    String? profesorSelNombre;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => OquaDialog(
          title: Text('Nuevo evento — ${dia.day}/${dia.month}/${dia.year}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: tituloCtrl,
                decoration: const InputDecoration(
                  labelText: 'Título (ej. Reunión de staff)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descripcionCtrl,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: horaInicioCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Hora inicio (ej. 18:00)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: horaFinCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Hora fin (ej. 19:00)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              StreamBuilder<QuerySnapshot>(
                stream: _db.collection('profesores').snapshots(),
                builder: (context, snap) {
                  if (!snap.hasData) return const SizedBox.shrink();
                  final profesores = snap.data!.docs
                      .map(
                        (d) => ProfesorModel.fromFirestore(
                          d.id,
                          d.data() as Map<String, dynamic>,
                        ),
                      )
                      .where((p) => p.activo)
                      .toList();
                  return DropdownButtonFormField<String?>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Profesor/staff relacionado (opcional)',
                      border: OutlineInputBorder(),
                    ),
                    initialValue: profesorSelId,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('— Ninguno —'),
                      ),
                      ...profesores.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.nombre),
                        ),
                      ),
                    ],
                    onChanged: (val) => setModalState(() {
                      profesorSelId = val;
                      profesorSelNombre = val == null
                          ? null
                          : profesores.firstWhere((p) => p.id == val).nombre;
                    }),
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (tituloCtrl.text.trim().isEmpty) return;
                final evento = EventoCalendarioModel(
                  id: '',
                  titulo: tituloCtrl.text.trim(),
                  descripcion: descripcionCtrl.text.trim(),
                  fecha: _inicioDia(dia),
                  horaInicio: horaInicioCtrl.text.trim().isEmpty
                      ? null
                      : horaInicioCtrl.text.trim(),
                  horaFin: horaFinCtrl.text.trim().isEmpty
                      ? null
                      : horaFinCtrl.text.trim(),
                  profesorId: profesorSelId,
                  profesorNombre: profesorSelNombre,
                  creadoPor: _uidActual,
                );
                await _repo.crearEvento(evento);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Guardar evento'),
            ),
          ],
        ),
      ),
    );
  }
}
