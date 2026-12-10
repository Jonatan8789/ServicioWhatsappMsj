import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:natatorio_app/features/profesores/profesor_model.dart';
import 'package:natatorio_app/features/asistencias/asistencia_model.dart';
import 'package:natatorio_app/services/registro_horas_profesores_service.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class NominaDiariaPage extends StatefulWidget {
  const NominaDiariaPage({super.key});

  @override
  State<NominaDiariaPage> createState() => _NominaDiariaPageState();
}

class _NominaDiariaPageState extends State<NominaDiariaPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String _filtroNombre = "";

  // 🎯 Staff Club: selector simple cuando el profesor/staff tiene más de
  // una actividad asignada (ej. Guardavidas + Maestranza).
  Future<String?> _elegirActividadParaFichaje(List<String> especialidades) {
    String seleccionada = especialidades.first;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('¿Qué actividad está fichando?'),
          content: DropdownButtonFormField<String>(
            initialValue: seleccionada,
            items: especialidades
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) =>
                setModalState(() => seleccionada = v ?? seleccionada),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, seleccionada),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _registrarAsistencia(ProfesorModel profesor, String tipo) async {
    // 🎯 Staff Club: con más de una actividad, se pregunta sólo al marcar
    // Entrada (momento en que se declara "para qué actividad" es esta
    // sesión) — a la Salida se reutiliza la misma, leída del propio doc de
    // Entrada, en vez de volver a preguntar.
    String actividadFichada = profesor.especialidades.isNotEmpty
        ? profesor.especialidades.first
        : '';
    if (tipo == 'Entrada' && profesor.especialidades.length > 1) {
      final elegida = await _elegirActividadParaFichaje(
        profesor.especialidades,
      );
      if (elegida == null) return;
      actividadFichada = elegida;
    }

    final hoy = DateTime.now();
    final String fechaStr =
        "${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}";
    final idRegistro = "${fechaStr}_${profesor.id}_$tipo";

    final asistencia = AsistenciaModel(
      id: idRegistro,
      profesorId: profesor.id,
      nombreProfesor: profesor.nombre,
      specialty: profesor.especialidades.join(
        ', ',
      ), // Uniendo especialidades en una cadena
      fecha: hoy,
      tipo: tipo,
      hora:
          "${hoy.hour.toString().padLeft(2, '0')}:${hoy.minute.toString().padLeft(2, '0')}",
    );

    try {
      final datosExtra = tipo == 'Entrada'
          ? {'actividadFichada': actividadFichada}
          : <String, dynamic>{};
      await _firestore
          .collection('asistencia')
          .doc(idRegistro)
          .set({...asistencia.toFirestore(), ...datosExtra});

      // 🚨 Persiste la sesión trabajada para la liquidación de profesores
      // (pago basado en asistencia real) apenas se cierra con una Salida.
      if (tipo == 'Salida') {
        final docEntrada = await _firestore
            .collection('asistencia')
            .doc("${fechaStr}_${profesor.id}_Entrada")
            .get();
        final DateTime? horaEntrada = docEntrada.exists
            ? (docEntrada.data()?['fecha'] as Timestamp?)?.toDate()
            : null;
        final String actividadEntrada =
            docEntrada.data()?['actividadFichada']?.toString() ??
            actividadFichada;
        if (horaEntrada != null) {
          await RegistroHorasProfesoresService.registrarSesionTrabajada(
            profesorId: profesor.id,
            nombreProfesor: profesor.nombre,
            horaEntrada: horaEntrada,
            horaSalida: hoy,
            actividad: actividadEntrada,
            idRegistro: idRegistro,
          );
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('¡$tipo registrada para ${profesor.nombre}!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al registrar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime hoy = DateTime.now();
    return Scaffold(
      backgroundColor: OquaColors.background,
      body: Padding(
        padding: const EdgeInsets.all(40.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // PANEL IZQUIERDO: Profesores
            Expanded(
              flex: 5,
              child: OquaCard(
                padding: const EdgeInsets.all(32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Control de Asistencia Diaria',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: OquaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'Buscar profesor por nombre...',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (val) =>
                          setState(() => _filtroNombre = val.toLowerCase()),
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _firestore
                            .collection('profesores')
                            .where('activo', isEqualTo: true)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final List<QueryDocumentSnapshot> docs =
                              snapshot.data!.docs;
                          final filteredDocs = docs.where((doc) {
                            final data = doc.data() as Map<String, dynamic>?;
                            final nombre = data != null
                                ? (data['nombre']?.toString().toLowerCase() ??
                                      "")
                                : "";
                            return nombre.contains(_filtroNombre);
                          }).toList();

                          return ListView.separated(
                            itemCount: filteredDocs.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, index) {
                              final doc = filteredDocs[index];
                              final profe = ProfesorModel.fromFirestore(
                                doc.id,
                                doc.data() as Map<String, dynamic>,
                              );
                              return ListTile(
                                title: Text(
                                  profe.nombre,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(profe.especialidades.join(', ')),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    OquaButton(
                                      label: 'Entrada',
                                      expand: false,
                                      onPressed: () => _registrarAsistencia(
                                        profe,
                                        'Entrada',
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OquaButton(
                                      label: 'Salida',
                                      expand: false,
                                      accentColor: OquaColors.warning,
                                      onPressed: () =>
                                          _registrarAsistencia(profe, 'Salida'),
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
            ),
            const SizedBox(width: 40),
            // PANEL DERECHO: Historial
            Expanded(
              flex: 4,
              child: OquaCard(
                padding: const EdgeInsets.all(32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fichadas de Hoy',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: OquaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _firestore
                            .collection('asistencia')
                            .where(
                              'fecha',
                              isGreaterThanOrEqualTo: Timestamp.fromDate(
                                DateTime(hoy.year, hoy.month, hoy.day),
                              ),
                            )
                            .orderBy('fecha', descending: true)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final registros = snapshot.data!.docs;
                          return ListView.builder(
                            itemCount: registros.length,
                            itemBuilder: (context, index) {
                              final doc = registros[index];
                              final asistencia = AsistenciaModel.fromFirestore(
                                doc.id,
                                doc.data() as Map<String, dynamic>,
                              );
                              final esEntrada = asistencia.tipo == 'Entrada';
                              return ListTile(
                                leading: Icon(
                                  esEntrada
                                      ? Icons.check_circle
                                      : Icons.remove_circle,
                                  color: esEntrada ? OquaColors.aqua : OquaColors.warning,
                                ),
                                title: Text(asistencia.nombreProfesor),
                                subtitle: Text(asistencia.tipo),
                                trailing: Text(
                                  asistencia.hora,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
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
            ),
          ],
        ),
      ),
    );
  }
}
