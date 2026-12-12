import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'profesor_model.dart';
import 'cronograma_model.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

/// Agrupa los `cronogramas` (1 doc = 1 bloque horario) que comparten
/// profesor + deporte + mismos días, para que un profesor que dicta la
/// misma actividad varias horas seguidas (ej. 8 a 11) se administre como
/// UNA sola unidad en la grilla, en vez de una fila suelta por hora.
class _GrupoCronograma {
  final String clave;
  final String idProfesor;
  final String nombreProfesor;
  final String deporte;
  final List<String> dias;
  // bloque horario -> id del doc 'cronogramas' que lo representa.
  final Map<String, String> docsPorBloque = {};

  _GrupoCronograma({
    required this.clave,
    required this.idProfesor,
    required this.nombreProfesor,
    required this.deporte,
    required this.dias,
  });
}

class CronogramasPage extends StatefulWidget {
  // 🧪 Override sólo para tests (fake_cloud_firestore) — en producción
  // siempre queda null y se usa el singleton real.
  final FirebaseFirestore? firestoreOverride;

  const CronogramasPage({super.key, this.firestoreOverride});

  @override
  State<CronogramasPage> createState() => _CronogramasPageState();
}

class _CronogramasPageState extends State<CronogramasPage> {
  late final FirebaseFirestore _db =
      widget.firestoreOverride ?? FirebaseFirestore.instance;
  final _formKey = GlobalKey<FormState>();

  List<String> _bloquesHorarios = [];
  List<String> _actividadesPermitidas = [];
  List<ProfesorModel> _profesoresCache = [];

  final List<String> _diasSemana = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
  ];
  final List<String> _diasSeleccionados = [];
  final Set<String> _bloquesSeleccionados = {};

  String? _profesorSelId;
  String? _profesorSelNombre;
  String? _deporteSel;
  bool _cargandoHorarios = true;
  String? _errorMensaje;

  // 📝 Modo edición: si no es null, "Vincular Horario" pasa a reconciliar
  // (update/create/delete) los docs del grupo en edición en vez de crear
  // docs nuevos desde cero — ver _guardarCronograma.
  String? _grupoEnEdicionClave;
  Map<String, String>? _docsOriginalesPorBloque;

  @override
  void initState() {
    super.initState();
    _cargarHorariosBase();
  }

  Future<void> _cargarHorariosBase() async {
    try {
      final horariosDoc = await _db
          .collection('configuracion')
          .doc('horarios')
          .get();

      List<String> bloquesCargados = [];

      if (horariosDoc.exists && horariosDoc.data() != null) {
        final data = horariosDoc.data()!;

        // Obtenemos el array guardado en el documento
        final raw =
            data['bloques'] ??
            data['lista'] ??
            data['horarios'] ??
            data['items'];

        if (raw is List) {
          for (var item in raw) {
            if (item is Map) {
              final inicio = item['horaInicio']?.toString().trim() ?? '';
              final fin = item['horaFin']?.toString().trim() ?? '';
              final nombre = item['nombre']?.toString().trim() ?? '';
              final id = item['id']?.toString().trim() ?? '';

              // 1. Si tenemos horaInicio y horaFin, armamos el rango visual completo
              if (inicio.isNotEmpty && fin.isNotEmpty) {
                if (nombre.isNotEmpty) {
                  bloquesCargados.add('$inicio a $fin hs ($nombre)');
                } else {
                  bloquesCargados.add('$inicio a $fin hs');
                }
              }
              // 2. Si falta alguna hora, usamos el identificador o nombre como fallback
              else if (nombre.isNotEmpty) {
                bloquesCargados.add(nombre);
              } else if (id.isNotEmpty) {
                bloquesCargados.add(id);
              }
            } else if (item is String) {
              bloquesCargados.add(item);
            }
          }
        }
      }

      setState(() {
        _bloquesHorarios = bloquesCargados;
        _cargandoHorarios = false;
        _errorMensaje = null;
      });
    } catch (e) {
      debugPrint('Error al cargar horarios: $e');
      setState(() {
        _errorMensaje = 'Error al cargar horarios: $e';
        _cargandoHorarios = false;
      });
    }
  }

  // 💾 Alta nueva: un doc por bloque tildado. Edición de un grupo existente:
  // reconcilia contra _docsOriginalesPorBloque — bloques que siguen se
  // ACTUALIZAN in-place (dispara 'actualizarOcurrenciasAlEditarCronograma'
  // en functions/index.js, que propaga el cambio al Calendario preservando
  // suplencias ya cargadas), bloques nuevos se crean, bloques destildados
  // se borran.
  Future<void> _guardarCronograma() async {
    if (_profesorSelId == null ||
        _deporteSel == null ||
        _bloquesSeleccionados.isEmpty ||
        _diasSeleccionados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Por favor, completa todos los campos, tildá al menos un bloque horario y un día.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final datosComunes = {
      'idProfesor': _profesorSelId!,
      'nombreProfesor': _profesorSelNombre!,
      'deporte': _deporteSel!,
      'dias': List<String>.from(_diasSeleccionados),
    };

    final batch = _db.batch();
    final originales = _docsOriginalesPorBloque;

    if (originales == null) {
      for (final bloque in _bloquesSeleccionados) {
        final ref = _db.collection('cronogramas').doc();
        batch.set(ref, {...datosComunes, 'idBloqueHorario': bloque});
      }
    } else {
      for (final bloque in _bloquesSeleccionados) {
        final docIdExistente = originales[bloque];
        if (docIdExistente != null) {
          batch.update(_db.collection('cronogramas').doc(docIdExistente), {
            ...datosComunes,
            'idBloqueHorario': bloque,
          });
        } else {
          final ref = _db.collection('cronogramas').doc();
          batch.set(ref, {...datosComunes, 'idBloqueHorario': bloque});
        }
      }
      for (final entry in originales.entries) {
        if (!_bloquesSeleccionados.contains(entry.key)) {
          batch.delete(_db.collection('cronogramas').doc(entry.value));
        }
      }
    }

    await batch.commit();
    _resetFormulario();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Cronograma guardado con éxito!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _resetFormulario() {
    setState(() {
      _diasSeleccionados.clear();
      _bloquesSeleccionados.clear();
      _profesorSelId = null;
      _profesorSelNombre = null;
      _deporteSel = null;
      _actividadesPermitidas = [];
      _grupoEnEdicionClave = null;
      _docsOriginalesPorBloque = null;
    });
  }

  void _editarGrupo(_GrupoCronograma grupo) {
    final profeConocido = _profesoresCache.firstWhere(
      (p) => p.id == grupo.idProfesor,
      orElse: () => ProfesorModel(
        id: grupo.idProfesor,
        nombre: grupo.nombreProfesor,
        dni: '',
        telefono: '',
        especialidades: [grupo.deporte],
        activo: true,
      ),
    );
    final actividades = List<String>.from(profeConocido.especialidades);
    if (!actividades.contains(grupo.deporte)) actividades.add(grupo.deporte);

    setState(() {
      _grupoEnEdicionClave = grupo.clave;
      _docsOriginalesPorBloque = Map<String, String>.from(
        grupo.docsPorBloque,
      );
      _profesorSelId = grupo.idProfesor;
      _profesorSelNombre = grupo.nombreProfesor;
      _actividadesPermitidas = actividades;
      _deporteSel = grupo.deporte;
      _diasSeleccionados
        ..clear()
        ..addAll(grupo.dias);
      _bloquesSeleccionados
        ..clear()
        ..addAll(grupo.docsPorBloque.keys);
    });
  }

  Future<void> _eliminarGrupo(_GrupoCronograma grupo) async {
    final batch = _db.batch();
    for (final docId in grupo.docsPorBloque.values) {
      batch.delete(_db.collection('cronogramas').doc(docId));
    }
    await batch.commit();
    if (_grupoEnEdicionClave == grupo.clave) _resetFormulario();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 📱 Por debajo de este ancho el formulario de asignación y la
          // grilla general no entran lado a lado (era un Row fijo
          // flex:1/flex:2): se apilan en una columna con scroll. La grilla
          // tiene adentro un Expanded+ListView, así que fuera del Row original
          // necesita una altura acotada para no quedar sin límite vertical.
          final bool esMovil = constraints.maxWidth < 700;

          if (esMovil) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildFormularioCronograma(),
                    const SizedBox(height: 20),
                    SizedBox(height: 450, child: _buildGrillaCronograma()),
                  ],
                ),
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(40.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // COLUMNA IZQUIERDA: Formulario
                Expanded(flex: 1, child: _buildFormularioCronograma()),
                const SizedBox(width: 40),

                // COLUMNA DERECHA: Grilla de cronograma general
                Expanded(flex: 2, child: _buildGrillaCronograma()),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFormularioCronograma() {
    final bool editando = _grupoEnEdicionClave != null;
    return OquaCard(
      padding: const EdgeInsets.all(32),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      editando
                          ? 'Editando cronograma de $_profesorSelNombre'
                          : 'Asignación de Cronograma',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: OquaColors.textPrimary,
                      ),
                    ),
                  ),
                  if (editando)
                    TextButton(
                      onPressed: _resetFormulario,
                      child: const Text('Cancelar edición'),
                    ),
                ],
              ),
              if (_errorMensaje != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMensaje!,
                  style: const TextStyle(color: OquaColors.danger, fontSize: 12),
                ),
              ],
              const SizedBox(height: 24),

              // Selector de Profesor con buscador (DropdownMenu nativo de
              // Flutter, enableFilter deja tipear para filtrar la lista —
              // con muchos profesores evita scrollear un combo plano).
              StreamBuilder<QuerySnapshot>(
                stream: _db.collection('profesores').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text(
                      'Error: ${snapshot.error}',
                      style: const TextStyle(color: OquaColors.danger),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const CircularProgressIndicator();
                  }

                  final docs = snapshot.data!.docs;

                  final listaProfes = docs
                      .map((doc) {
                        final data = doc.data() as Map<String, dynamic>;

                        List<String> especialidadesAux = [];
                        if (data['especialidades'] != null &&
                            data['especialidades'] is List) {
                          especialidadesAux = List<String>.from(
                            data['especialidades'],
                          );
                        } else if (data['especialidad'] != null) {
                          especialidadesAux = [data['especialidad'].toString()];
                        }

                        return ProfesorModel(
                          id: doc.id,
                          nombre: data['nombre'] ?? 'Sin Nombre',
                          dni: data['dni'] ?? '',
                          telefono: data['telefono'] ?? '',
                          especialidades: especialidadesAux,
                          activo: data['activo'] ?? true,
                        );
                      })
                      .where((p) => p.activo)
                      .toList();
                  _profesoresCache = listaProfes;

                  if (listaProfes.isEmpty) {
                    return const Text(
                      'No hay profesores registrados o activos.',
                      style: TextStyle(color: OquaColors.warning),
                    );
                  }

                  return SizedBox(
                    width: double.infinity,
                    child: DropdownMenu<String>(
                      key: ValueKey('profesor_$_profesorSelId'),
                      enableFilter: true,
                      requestFocusOnTap: true,
                      label: const Text('Seleccionar Profesor'),
                      initialSelection: _profesorSelId,
                      dropdownMenuEntries: listaProfes
                          .map(
                            (p) => DropdownMenuEntry<String>(
                              value: p.id,
                              label: p.nombre,
                            ),
                          )
                          .toList(),
                      onSelected: (val) {
                        if (val == null) return;
                        setState(() {
                          _profesorSelId = val;
                          final profeElegido = listaProfes.firstWhere(
                            (p) => p.id == val,
                          );
                          _profesorSelNombre = profeElegido.nombre;
                          _actividadesPermitidas = List<String>.from(
                            profeElegido.especialidades,
                          );

                          if (_actividadesPermitidas.length == 1) {
                            _deporteSel = _actividadesPermitidas.first;
                          } else if (!_actividadesPermitidas.contains(
                            _deporteSel,
                          )) {
                            _deporteSel = null;
                          }
                        });
                      },
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              // Selector de Deporte / Actividad
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Actividad / Clase',
                  border: OutlineInputBorder(),
                  hintText: 'Selecciona primero un profesor',
                ),
                initialValue: _deporteSel,
                items: _actividadesPermitidas
                    .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (val) => setState(() => _deporteSel = val),
              ),
              const SizedBox(height: 20),

              // Selector de Bloques Horarios — multi-selección: un profesor
              // que dicta la misma actividad varias horas seguidas (ej. 8 a
              // 11) se carga tildando los 3 bloques y guardando una sola vez,
              // en vez de repetir el alta bloque por bloque.
              const Text(
                'Bloques horarios:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: OquaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              _cargandoHorarios
                  ? const CircularProgressIndicator()
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          {..._bloquesHorarios, ..._bloquesSeleccionados}
                              .toList()
                              .map((bloque) {
                                final bool seleccionado = _bloquesSeleccionados
                                    .contains(bloque);
                                return FilterChip(
                                  label: Text(bloque),
                                  selected: seleccionado,
                                  selectedColor: OquaColors.aqua.withValues(
                                    alpha: 0.15,
                                  ),
                                  checkmarkColor: OquaColors.aqua,
                                  labelStyle: TextStyle(
                                    color: seleccionado
                                        ? OquaColors.petrol
                                        : OquaColors.textPrimary,
                                    fontWeight: seleccionado
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                  onSelected: (bool valor) {
                                    setState(() {
                                      if (valor) {
                                        _bloquesSeleccionados.add(bloque);
                                      } else {
                                        _bloquesSeleccionados.remove(bloque);
                                      }
                                    });
                                  },
                                );
                              })
                              .toList(),
                    ),
              const SizedBox(height: 24),

              // Selector Multi-Días
              const Text(
                'Días de dictado:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: OquaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _diasSemana.map((dia) {
                  final bool seleccionado = _diasSeleccionados.contains(dia);
                  return FilterChip(
                    label: Text(dia),
                    selected: seleccionado,
                    selectedColor: OquaColors.aqua.withValues(alpha: 0.15),
                    checkmarkColor: OquaColors.aqua,
                    labelStyle: TextStyle(
                      color: seleccionado
                          ? OquaColors.petrol
                          : OquaColors.textPrimary,
                      fontWeight: seleccionado
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                    onSelected: (bool valor) {
                      setState(() {
                        if (valor) {
                          _diasSeleccionados.add(dia);
                        } else {
                          _diasSeleccionados.remove(dia);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 32),

              OquaButton(
                label: editando ? 'Guardar cambios' : 'Vincular Horario',
                icon: editando
                    ? Icons.save_rounded
                    : Icons.calendar_today_rounded,
                onPressed: _guardarCronograma,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrillaCronograma() {
    return OquaCard(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cronograma General de Clases',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: OquaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _db.collection('cronogramas').snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;

                if (docs.isEmpty) {
                  return const Center(
                    child: Text(
                      'No hay grillas de horarios asignadas todavía.',
                      style: TextStyle(color: OquaColors.textSecondary),
                    ),
                  );
                }

                final gruposPorClave = <String, _GrupoCronograma>{};
                for (final doc in docs) {
                  final crono = CronogramaModel.fromFirestore(
                    doc.id,
                    doc.data() as Map<String, dynamic>,
                  );
                  final diasOrdenados = List<String>.from(crono.dias)
                    ..sort(
                      (a, b) => _diasSemana
                          .indexOf(a)
                          .compareTo(_diasSemana.indexOf(b)),
                    );
                  final clave =
                      '${crono.idProfesor}|${crono.deporte}|${diasOrdenados.join(',')}';
                  final grupo = gruposPorClave.putIfAbsent(
                    clave,
                    () => _GrupoCronograma(
                      clave: clave,
                      idProfesor: crono.idProfesor,
                      nombreProfesor: crono.nombreProfesor,
                      deporte: crono.deporte,
                      dias: diasOrdenados,
                    ),
                  );
                  grupo.docsPorBloque[crono.idBloqueHorario] = crono.id;
                }
                final grupos = gruposPorClave.values.toList()
                  ..sort((a, b) => a.nombreProfesor.compareTo(b.nombreProfesor));

                return ListView.separated(
                  itemCount: grupos.length,
                  separatorBuilder: (_, _) =>
                      Divider(color: OquaColors.surfaceBorder),
                  itemBuilder: (context, index) {
                    final grupo = grupos[index];
                    final bloques = grupo.docsPorBloque.keys.toList()..sort();

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: OquaColors.aqua.withValues(alpha: 0.12),
                        child: const Icon(
                          Icons.more_time_rounded,
                          color: OquaColors.aqua,
                        ),
                      ),
                      title: Text(
                        "${grupo.deporte} — ${grupo.nombreProfesor}",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: OquaColors.textPrimary,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(
                          "Días: ${grupo.dias.join(', ')}\nBloques: ${bloques.join(', ')}",
                          style: const TextStyle(
                            fontSize: 13,
                            color: OquaColors.textSecondary,
                          ),
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.edit_rounded,
                              color: OquaColors.aqua,
                            ),
                            tooltip: 'Editar',
                            onPressed: () => _editarGrupo(grupo),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_sweep_rounded,
                              color: OquaColors.danger,
                            ),
                            tooltip: 'Eliminar',
                            onPressed: () => _eliminarGrupo(grupo),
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
    );
  }
}
