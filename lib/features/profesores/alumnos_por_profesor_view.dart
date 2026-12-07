import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'profesor_model.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class AlumnosPorProfesorView extends StatefulWidget {
  final ProfesorModel profesor;

  const AlumnosPorProfesorView({super.key, required this.profesor});

  @override
  State<AlumnosPorProfesorView> createState() => _AlumnosPorProfesorViewState();
}

class _AlumnosPorProfesorViewState extends State<AlumnosPorProfesorView> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String? _diaSeleccionado;
  String? _actividadSeleccionada;

  // 💸 Antes esta vista (y el diálogo de "Asignar Manual") streameaban en
  // vivo la colección ENTERA de socios, cada uno por su cuenta — dos
  // listeners completos por cada profesor que se mira. Ahora se trae una
  // sola vez y se comparte entre ambos usos; "Actualizar" la refresca.
  List<QueryDocumentSnapshot> _todosLosSocios = [];
  bool _cargandoSocios = true;

  Future<void> _cargarSocios() async {
    setState(() => _cargandoSocios = true);
    final snap = await _firestore.collection('socios').get();
    if (mounted) {
      setState(() {
        _todosLosSocios = snap.docs;
        _cargandoSocios = false;
      });
    }
  }

  final List<String> _diasSemana = [
    'Todos',
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
  ];

  @override
  void initState() {
    super.initState();
    // Si el profe tiene especialidades, seleccionamos la primera por defecto
    if (widget.profesor.especialidades.isNotEmpty) {
      _actividadSeleccionada = widget.profesor.especialidades.first;
    }
    _cargarSocios();
  }

  @override
  void didUpdateWidget(covariant AlumnosPorProfesorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profesor.id != widget.profesor.id) {
      setState(() {
        _diaSeleccionado = null;
        _actividadSeleccionada = widget.profesor.especialidades.isNotEmpty
            ? widget.profesor.especialidades.first
            : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return OquaCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Encabezado
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alumnos de ${widget.profesor.nombre}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: OquaColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Especialidades: ${widget.profesor.especialidades.join(", ")}',
                      style: const TextStyle(color: OquaColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualizar lista de socios',
                icon: const Icon(Icons.refresh_rounded, color: OquaColors.petrol),
                onPressed: _cargarSocios,
              ),
              const SizedBox(width: 8),
              OquaButton(
                label: 'Asignar Manual',
                icon: Icons.add,
                expand: false,
                onPressed: () => _mostrarDialogoAsignacionManual(context),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Filtros por Día y Actividad
          Row(
            children: [
              // Filtro por Actividad / Especialidad
              Expanded(
                child: DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    labelText: 'Filtrar por Actividad',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  value: _actividadSeleccionada,
                  items: widget.profesor.especialidades
                      .map(
                        (act) => DropdownMenuItem(value: act, child: Text(act)),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setState(() => _actividadSeleccionada = val),
                ),
              ),
              const SizedBox(width: 16),

              // Filtro por Día de la Semana
              Expanded(
                child: DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    labelText: 'Filtrar por Día',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  value: _diaSeleccionado ?? 'Todos',
                  items: _diasSemana
                      .map(
                        (dia) => DropdownMenuItem(value: dia, child: Text(dia)),
                      )
                      .toList(),
                  onChanged: (val) => setState(() {
                    _diaSeleccionado = (val == 'Todos') ? null : val;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Lista de Alumnos Filtrados
          Expanded(
            child: Builder(
              builder: (context) {
                if (_cargandoSocios) {
                  return const Center(child: CircularProgressIndicator());
                }

                return StreamBuilder<QuerySnapshot>(
                  stream: _firestore
                      .collection('inscripciones')
                      .where('profesorId', isEqualTo: widget.profesor.id)
                      .where('activa', isEqualTo: true)
                      .snapshots(),
                  builder: (context, manualSnapshot) {
                    if (!manualSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final idsManuales = manualSnapshot.data!.docs
                        .map(
                          (doc) =>
                              (doc.data() as Map<String, dynamic>)['socioId']
                                  ?.toString(),
                        )
                        .toSet();

                    final alumnosFiltrados = _todosLosSocios.where((
                      doc,
                    ) {
                      final data = doc.data() as Map<String, dynamic>;

                      // Filtro por actividad
                      final deporteSocio = data['deporte'] ?? '';
                      final coincideDeporte =
                          _actividadSeleccionada == null ||
                          deporteSocio == _actividadSeleccionada;

                      // Filtro por día
                      final List<dynamic> diasSocio = data['dias'] ?? [];
                      final coincideDia =
                          _diaSeleccionado == null ||
                          diasSocio.contains(_diaSeleccionado);

                      final esManual = idsManuales.contains(doc.id);

                      return (coincideDeporte && coincideDia) || esManual;
                    }).toList();

                    if (alumnosFiltrados.isEmpty) {
                      return const Center(
                        child: Text(
                          'No hay alumnos para los filtros seleccionados.',
                          style: TextStyle(color: OquaColors.textSecondary),
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: alumnosFiltrados.length,
                      separatorBuilder: (_, _) =>
                          Divider(color: OquaColors.surfaceBorder),
                      itemBuilder: (context, index) {
                        final doc = alumnosFiltrados[index];
                        final data = doc.data() as Map<String, dynamic>;
                        final esManual = idsManuales.contains(doc.id);

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: esManual
                                ? OquaColors.warning.withValues(alpha: 0.12)
                                : OquaColors.aqua.withValues(alpha: 0.12),
                            child: Icon(
                              Icons.school,
                              color: esManual ? OquaColors.warning : OquaColors.aqua,
                            ),
                          ),
                          title: Text(
                            data['nombre'] ?? 'Socio sin nombre',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: OquaColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            esManual
                                ? 'Asignación Manual'
                                : 'Actividad: ${data['deporte'] ?? 'N/A'} • Días: ${(data['dias'] as List?)?.join(', ') ?? 'Sin día'}',
                            style: const TextStyle(color: OquaColors.textSecondary),
                          ),
                          trailing: esManual
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: OquaColors.danger,
                                  ),
                                  onPressed: () {
                                    final docManual = manualSnapshot.data!.docs
                                        .firstWhere(
                                          (mDoc) =>
                                              (mDoc.data()
                                                  as Map<
                                                    String,
                                                    dynamic
                                                  >)['socioId'] ==
                                              doc.id,
                                        );
                                    _firestore
                                        .collection('inscripciones')
                                        .doc(docManual.id)
                                        .delete();
                                  },
                                )
                              : const Chip(
                                  label: Text(
                                    'Auto',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: OquaColors.aqua,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  backgroundColor: OquaColors.mint,
                                  side: BorderSide.none,
                                ),
                        );
                      },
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

  void _mostrarDialogoAsignacionManual(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return OquaDialog(
          title: const Text('Asignar Alumno Manualmente'),
          content: SizedBox(
            width: 400,
            height: 300,
            child: Builder(
              builder: (context) {
                if (_cargandoSocios) {
                  return const Center(child: CircularProgressIndicator());
                }
                final socios = _todosLosSocios;

                return ListView.builder(
                  itemCount: socios.length,
                  itemBuilder: (context, index) {
                    final socioDoc = socios[index];
                    final socioData = socioDoc.data() as Map<String, dynamic>;

                    return ListTile(
                      title: Text(socioData['nombre'] ?? ''),
                      subtitle: Text('DNI: ${socioData['dni'] ?? ''}'),
                      trailing: const Icon(
                        Icons.add_circle_outline,
                        color: OquaColors.success,
                      ),
                      onTap: () async {
                        await _firestore.collection('inscripciones').add({
                          'socioId': socioDoc.id,
                          'socioNombre': socioData['nombre'],
                          'profesorId': widget.profesor.id,
                          'profesorNombre': widget.profesor.nombre,
                          'activa': true,
                          'fechaInscripcion': Timestamp.now(),
                        });
                        if (context.mounted) Navigator.pop(context);
                      },
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }
}
