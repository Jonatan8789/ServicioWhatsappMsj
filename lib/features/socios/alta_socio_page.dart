import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'socio_model.dart';
import 'asignacion_deportiva_model.dart';
import 'bloque_horario_model.dart';
import 'promocion_ingreso_model.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class AltaSocioPage extends StatefulWidget {
  final VoidCallback onVolver;
  const AltaSocioPage({super.key, required this.onVolver});

  @override
  State<AltaSocioPage> createState() => _AltaSocioPageState();
}

/// Un (día, bloque horario) dentro de una [_AsignacionFormState] en edición.
class _HorarioFormState {
  String? dia;
  String? idBloqueHorario;
}

/// Estado de edición de una "card" de deporte en el formulario. Se convierte
/// en un [AsignacionDeportivaModel] recién al guardar.
class _AsignacionFormState {
  String? deporte;
  String? frecuencia;
  bool activo = true;
  List<_HorarioFormState> horarios = [_HorarioFormState()];
}

class _AltaSocioPageState extends State<AltaSocioPage> {
  final _formKey = GlobalKey<FormState>();
  bool _guardando = false;
  bool _cargandoConfig = true;

  // Controladores Base
  final TextEditingController _dniController = TextEditingController();
  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _telefonoController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _contactoEmergenciaController =
      TextEditingController();
  final TextEditingController _contactoEmergencia2Controller =
      TextEditingController();
  final TextEditingController _obraSocialNombreController =
      TextEditingController();
  final TextEditingController _obraSocialNumeroController =
      TextEditingController();
  final TextEditingController _obraSocialPlanController =
      TextEditingController();

  // Controladores Convenio Escolar
  bool _esEstudianteEscuela = false;
  final TextEditingController _colegioController = TextEditingController();
  final TextEditingController _gradoAnioController = TextEditingController();
  final TextEditingController _descuentoPorcentajeController =
      TextEditingController(text: '0');

  DateTime? _fechaNacimiento;
  DateTime? _vencimientoApto;
  DateTime? _vencimientoPediculosisMicosis;

  // Variables Multimedia
  Uint8List? _fotoBytes;
  String? _fotoNombre;
  Uint8List? _aptoBytes;
  String? _aptoNombre;
  Uint8List? _fichaAdminBytes;
  String? _fichaAdminNombre;

  // Configuración de Firebase
  List<String> _opcionesDeportes = [];
  List<String> _opcionesFrecuencia = [];
  List<BloqueHorarioModel> _opcionesHorarios = [];

  final List<_AsignacionFormState> _asignaciones = [_AsignacionFormState()];

  final List<String> _diasSemana = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
  ];

  List<PromocionIngresoModel> _promosDisponibles = [];
  PromocionIngresoModel? _promoSeleccionada;

  @override
  void initState() {
    super.initState();
    _cargarConfiguracion();
    _cargarPromociones();
  }

  Future<void> _cargarPromociones() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('promociones_ingreso')
          .where('activa', isEqualTo: true)
          .get();
      if (mounted) {
        setState(() {
          _promosDisponibles =
              snap.docs.map((d) => PromocionIngresoModel.fromFirestore(d)).toList();
        });
      }
    } catch (_) {
      // No bloquea el alta si falla — simplemente no se ofrece ninguna promo.
    }
  }

  @override
  void dispose() {
    _dniController.dispose();
    _nombreController.dispose();
    _telefonoController.dispose();
    _emailController.dispose();
    _contactoEmergenciaController.dispose();
    _contactoEmergencia2Controller.dispose();
    _obraSocialNombreController.dispose();
    _obraSocialNumeroController.dispose();
    _obraSocialPlanController.dispose();
    _colegioController.dispose();
    _gradoAnioController.dispose();
    _descuentoPorcentajeController.dispose();
    super.dispose();
  }

  Future<void> _cargarConfiguracion() async {
    try {
      final configRef = FirebaseFirestore.instance.collection('configuracion');
      final resultados = await Future.wait([
        configRef.doc('deportes').get(),
        configRef.doc('frecuencias').get(),
        configRef.doc('horarios').get(),
      ]);

      if (mounted) {
        setState(() {
          if (resultados[0].exists && resultados[0].data() != null) {
            var data = resultados[0].data() as Map<String, dynamic>;
            _opcionesDeportes = List<String>.from(data['lista'] ?? []);
          }
          if (resultados[1].exists && resultados[1].data() != null) {
            var data = resultados[1].data() as Map<String, dynamic>;
            _opcionesFrecuencia = List<String>.from(data['lista'] ?? []);
          }
          if (resultados[2].exists && resultados[2].data() != null) {
            var data = resultados[2].data() as Map<String, dynamic>;
            if (data.containsKey('bloques')) {
              var bloquesRaw = data['bloques'] as List<dynamic>;
              _opcionesHorarios = bloquesRaw
                  .map(
                    (b) =>
                        BloqueHorarioModel.fromMap(b as Map<String, dynamic>),
                  )
                  .toList();
            }
          }
          _cargandoConfig = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargandoConfig = false);
      }
    }
  }

  // 🚨 Antes no había ningún límite: se podía adjuntar una foto/escaneo de
  // varias decenas de MB sin aviso, lento en Flutter Web e infla el costo de
  // Storage sin necesidad.
  static const int _tamanioMaximoBytes = 8 * 1024 * 1024; // 8 MB

  bool _archivoDentroDelLimite(int bytes) {
    if (bytes <= _tamanioMaximoBytes) return true;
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
    return false;
  }

  Future<void> _seleccionarFoto() async {
    final resultado = await FilePicker.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (resultado != null && resultado.files.first.bytes != null) {
      final bytes = resultado.files.first.bytes!;
      if (!_archivoDentroDelLimite(bytes.length)) return;
      setState(() {
        _fotoBytes = bytes;
        _fotoNombre = resultado.files.first.name;
      });
    }
  }

  Future<void> _seleccionarApto() async {
    final resultado = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (resultado != null && resultado.files.first.bytes != null) {
      final bytes = resultado.files.first.bytes!;
      if (!_archivoDentroDelLimite(bytes.length)) return;
      setState(() {
        _aptoBytes = bytes;
        _aptoNombre = resultado.files.first.name;
      });
    }
  }

  // 🚨 Antes devolvía '' en error, indistinguible de "no había nada para
  // subir": el llamador no podía saber si el upload realmente falló.
  Future<void> _seleccionarFichaAdministrativa() async {
    final resultado = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (resultado != null && resultado.files.first.bytes != null) {
      final bytes = resultado.files.first.bytes!;
      if (!_archivoDentroDelLimite(bytes.length)) return;
      setState(() {
        _fichaAdminBytes = bytes;
        _fichaAdminNombre = resultado.files.first.name;
      });
    }
  }

  Future<String?> _subirArchivo(
    Uint8List bytes,
    String carpeta,
    String prefijo,
    String nombreOriginal,
  ) async {
    try {
      final extension = nombreOriginal.contains('.')
          ? nombreOriginal.split('.').last.toLowerCase()
          : 'jpg';
      final nombreFinal =
          '${prefijo}_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final ref = FirebaseStorage.instance.ref().child('$carpeta/$nombreFinal');

      final metadata = SettableMetadata(
        contentType: extension == 'pdf'
            ? 'application/pdf'
            : 'image/$extension',
      );

      final uploadTask = await ref.putData(bytes, metadata);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      debugPrint('Error subiendo archivo: $e');
      return null;
    }
  }

  // 📣 DIÁLOGO DE NOTIFICACIÓN CON EL NÚMERO DE SOCIO ASIGNADO
  void _mostrarConfirmacionSocio(String numeroSocio, String nombreSocio) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: OquaColors.success, size: 28),
            SizedBox(width: 10),
            Text('¡Alta Exitosa!'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'El socio $nombreSocio ha sido registrado correctamente.',
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: OquaColors.mint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: OquaColors.aqua.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.badge_rounded, color: OquaColors.aqua),
                  const SizedBox(width: 10),
                  Text(
                    'Número Asignado: N° $numeroSocio',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: OquaColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          OquaButton(
            label: 'Entendido',
            expand: false,
            onPressed: () {
              Navigator.pop(ctx);
              widget.onVolver();
            },
          ),
        ],
      ),
    );
  }

  // 🚨 Antes: `docs.length + 1` — releía TODA la colección en cada alta y
  // dos altas simultáneas podían calcular el mismo número. Ahora usa un
  // contador atómico (transacción de Firestore), que además bootstrapea
  // desde la cantidad actual de socios la primera vez que se usa, para no
  // colisionar con la numeración manual/migrada previa.
  Future<String> _obtenerProximoNumeroSocio() async {
    final db = FirebaseFirestore.instance;
    final contadorRef = db.collection('configuracion').doc('contador_socios');

    final contadorSnap = await contadorRef.get();
    int? valorInicialBootstrap;
    if (!contadorSnap.exists) {
      final totalActual = await db.collection('socios').count().get();
      valorInicialBootstrap = (totalActual.count ?? 0) + 1;
    }

    final int siguiente = await db.runTransaction<int>((tx) async {
      final snap = await tx.get(contadorRef);
      final int valor = (snap.exists && snap.data()?['siguienteNumero'] != null)
          ? (snap.data()!['siguienteNumero'] as num).toInt()
          : (valorInicialBootstrap ?? 1);
      tx.set(contadorRef, {
        'siguienteNumero': valor + 1,
      }, SetOptions(merge: true));
      return valor;
    });

    return siguiente.toString().padLeft(4, '0');
  }

  Future<void> _guardarSocio() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _guardando = true);

    try {
      String fotoUrlFinal = '';
      String aptoUrlFinal = '';
      String fichaAdminUrlFinal = '';
      bool fotoFallo = false;
      bool aptoFallo = false;
      bool fichaAdminFallo = false;
      final dni = _dniController.text.trim();
      final nombreSocio = _nombreController.text.trim();

      if (_fotoBytes != null && _fotoNombre != null) {
        final resultado = await _subirArchivo(
          _fotoBytes!,
          'socios/fotos',
          dni.isEmpty ? 'foto' : dni,
          _fotoNombre!,
        );
        if (resultado != null) {
          fotoUrlFinal = resultado;
        } else {
          fotoFallo = true;
        }
      }
      if (_aptoBytes != null && _aptoNombre != null) {
        final resultado = await _subirArchivo(
          _aptoBytes!,
          'socios/aptos',
          dni.isEmpty ? 'apto' : dni,
          _aptoNombre!,
        );
        if (resultado != null) {
          aptoUrlFinal = resultado;
        } else {
          aptoFallo = true;
        }
      }
      if (_fichaAdminBytes != null && _fichaAdminNombre != null) {
        final resultado = await _subirArchivo(
          _fichaAdminBytes!,
          'socios/fichas_administrativas',
          dni.isEmpty ? 'ficha' : dni,
          _fichaAdminNombre!,
        );
        if (resultado != null) {
          fichaAdminUrlFinal = resultado;
        } else {
          fichaAdminFallo = true;
        }
      }

      final numeroSocioStr = await _obtenerProximoNumeroSocio();

      final nuevoDocSocioRef = FirebaseFirestore.instance
          .collection('socios')
          .doc();

      final numLimpio = _telefonoController.text.replaceAll(
        RegExp(r'[\s\-\+]'),
        '',
      );

      final List<AsignacionDeportivaModel> asignacionesFinal = [];
      for (final a in _asignaciones) {
        if (a.deporte == null || a.deporte!.isEmpty) continue;
        final horarios = a.horarios
            .where((h) => h.dia != null && h.idBloqueHorario != null)
            .map(
              (h) => HorarioAsignacion(
                dia: h.dia!,
                idBloqueHorario: h.idBloqueHorario!,
              ),
            )
            .toList();
        asignacionesFinal.add(
          AsignacionDeportivaModel(
            deporte: a.deporte!,
            frecuencia: a.frecuencia ?? 'Sin Especificar',
            horarios: horarios,
            activo: a.activo,
          ),
        );
      }
      final mirror = mirrorDeportivoDesdeAsignaciones(asignacionesFinal);

      final nuevoSocio = SocioModel(
        id: nuevoDocSocioRef.id,
        numeroSocio: numeroSocioStr,
        nombre: nombreSocio,
        dni: dni,
        telefono: numLimpio,
        fotoUrl: fotoUrlFinal,
        aptoUrl: aptoUrlFinal,
        fechaAlta: DateTime.now(),
        activo: true,
        fechaNacimiento: _fechaNacimiento,
        vencimientoAptoMedico:
            _vencimientoApto ?? DateTime.now().add(const Duration(days: 365)),
        vencimientoPediculosisMicosis:
            _vencimientoPediculosisMicosis ??
            DateTime.now().add(const Duration(days: 182)),
        contactoEmergencia: _contactoEmergenciaController.text.trim(),
        contactoEmergencia2: _contactoEmergencia2Controller.text.trim(),
        obraSocialNombre: _obraSocialNombreController.text.trim(),
        obraSocialNumero: _obraSocialNumeroController.text.trim(),
        obraSocialPlan: _obraSocialPlanController.text.trim(),
        fichaAdministrativaUrl: fichaAdminUrlFinal,
        asignacionesDeportivas: asignacionesFinal,
        deporte: mirror.deporte.isEmpty ? 'Socio Natatorio' : mirror.deporte,
        frecuencia: mirror.frecuencia.isEmpty
            ? 'Sin Especificar'
            : mirror.frecuencia,
        dias: mirror.dias,
        idBloqueHorario: mirror.idBloqueHorario,
        saldoCuentaCorriente: 0.0,
        esEstudianteEscuela: _esEstudianteEscuela,
        colegioInstitucion: _esEstudianteEscuela
            ? _colegioController.text.trim()
            : null,
        gradoAnio: _esEstudianteEscuela
            ? _gradoAnioController.text.trim()
            : null,
        descuentoEscolarPorcentaje: _esEstudianteEscuela
            ? (double.tryParse(_descuentoPorcentajeController.text.trim()) ??
                  0.0)
            : 0.0,
        descuentoIngresoPorcentaje: _promoSeleccionada?.descuentoPorcentaje ?? 0.0,
        descuentoIngresoHasta: _promoSeleccionada != null
            ? calcularDescuentoIngresoHasta(
                fechaAlta: DateTime.now(),
                duracionMeses: _promoSeleccionada!.duracionMeses,
              )
            : null,
        promoIngresoNombre: _promoSeleccionada?.nombre,
        matriculaAlDia: _promoSeleccionada?.matriculaBonificada ?? false,
        fechaPagoMatricula:
            _promoSeleccionada?.matriculaBonificada == true ? DateTime.now() : null,
      );

      final mapData = nuevoSocio.toFirestore();
      mapData['email'] = _emailController.text.trim().toLowerCase();

      // 🎟️ Matrícula bonificada por promo: además del flag en el socio, hay
      // que dejar el registro en 'matriculas_pagas/{año}' — es lo que
      // consulta el POS (pos_caja_page.dart: _verificarMatriculaAnual) antes
      // de ofrecer cobrarla; sin este doc, igual aparecería como pendiente.
      if (_promoSeleccionada?.matriculaBonificada == true) {
        final batch = FirebaseFirestore.instance.batch();
        batch.set(nuevoDocSocioRef, mapData);
        batch.set(
          nuevoDocSocioRef
              .collection('matriculas_pagas')
              .doc(DateTime.now().year.toString()),
          {
            'fecha': DateTime.now(),
            'monto': 0,
            'medioPago': 'Bonificada por promoción: ${_promoSeleccionada!.nombre}',
          },
        );
        await batch.commit();
      } else {
        await nuevoDocSocioRef.set(mapData);
      }

      if (mounted) {
        setState(() => _guardando = false);
        if (fotoFallo || aptoFallo || fichaAdminFallo) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Socio guardado, pero ${[if (fotoFallo) 'la foto', if (aptoFallo) 'el apto médico', if (fichaAdminFallo) 'la ficha administrativa'].join(' y ')} no se pudo subir. Podés reintentarlo luego editando la ficha.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
        _mostrarConfirmacionSocio(numeroSocioStr, nombreSocio);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar socio: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildCardAsignacionDeportiva(int index, _AsignacionFormState asign) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OquaColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: OquaColors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Deporte ${index + 1}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: OquaColors.petrol,
                  ),
                ),
              ),
              if (_asignaciones.length > 1)
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: OquaColors.danger,
                  ),
                  tooltip: 'Quitar este deporte',
                  onPressed: () =>
                      setState(() => _asignaciones.removeAt(index)),
                ),
              Switch(
                value: asign.activo,
                activeColor: OquaColors.aqua,
                onChanged: (val) => setState(() => asign.activo = val),
              ),
              const Text('Activo', style: TextStyle(fontSize: 13)),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'Deporte',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.sports_rounded),
            ),
            value: asign.deporte,
            items: _opcionesDeportes
                .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                .toList(),
            onChanged: (val) => setState(() => asign.deporte = val),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'Frecuencia Semanal',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.calendar_month_rounded),
            ),
            value: asign.frecuencia,
            items: _opcionesFrecuencia
                .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                .toList(),
            onChanged: (val) => setState(() => asign.frecuencia = val),
          ),
          const SizedBox(height: 16),
          const Text(
            'Días y horarios:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 8),
          ...asign.horarios.asMap().entries.map((entry) {
            final hIndex = entry.key;
            final horario = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Día',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      value: horario.dia,
                      items: _diasSemana
                          .map(
                            (d) => DropdownMenuItem(value: d, child: Text(d)),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => horario.dia = val),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Horario',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      value: horario.idBloqueHorario,
                      items: _opcionesHorarios
                          .map(
                            (h) => DropdownMenuItem(
                              value: h.id,
                              child: Text(
                                h.etiquetaVisual,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => horario.idBloqueHorario = val),
                    ),
                  ),
                  if (asign.horarios.length > 1)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () =>
                          setState(() => asign.horarios.removeAt(hIndex)),
                    ),
                ],
              ),
            );
          }),
          TextButton.icon(
            onPressed: () =>
                setState(() => asign.horarios.add(_HorarioFormState())),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Agregar horario'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargandoConfig) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: OquaColors.background,
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            color: OquaColors.surface,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  onPressed: widget.onVolver,
                ),
                const SizedBox(width: 16),
                // 📱 En pantallas angostas el título no entra completo junto
                // al botón de volver: se recorta en vez de desbordar.
                const Expanded(
                  child: Text(
                    'Ficha de Alta de Socio',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: OquaColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 📱 Por debajo de este ancho los dos paneles del formulario
                // (datos personales / asignación deportiva) quedan demasiado
                // angostos lado a lado: se apilan uno debajo del otro dentro
                // del mismo scroll, sin Expanded (en Column cada panel toma
                // su altura natural).
                final bool esMovil = constraints.maxWidth < 700;

                final Widget panelDatosPersonales = OquaCard(
                  padding: EdgeInsets.all(esMovil ? 20 : 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1. Datos Personales',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.petrol,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 65,
                              backgroundColor: OquaColors.surfaceMuted,
                              child: _fotoBytes != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(65),
                                      child: Image.memory(
                                        _fotoBytes!,
                                        width: 130,
                                        height: 130,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.person_rounded,
                                      size: 60,
                                      color: OquaColors.textSecondary,
                                    ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: CircleAvatar(
                                backgroundColor: OquaColors.aqua,
                                radius: 20,
                                child: IconButton(
                                  icon: const Icon(
                                    Icons.camera_alt_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                  onPressed: _seleccionarFoto,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_fotoNombre != null)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              _fotoNombre!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: OquaColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 32),

                      // 🟢 ÚNICO CAMPO OBLIGATORIO
                      TextFormField(
                        controller: _nombreController,
                        decoration: const InputDecoration(
                          labelText: 'Apellido y Nombre *',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.badge_rounded),
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'El Apellido y Nombre es obligatorio'
                            : null,
                      ),
                      const SizedBox(height: 20),

                      // 🟡 CAMPOS OPCIONALES
                      TextFormField(
                        controller: _dniController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'DNI / Identificación (Opcional)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.remember_me_rounded),
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _telefonoController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Teléfono / WhatsApp (Opcional)',
                          hintText: 'Ej: 5491112345678',
                          prefixIcon: Icon(Icons.phone_android_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Correo Electrónico (Opcional)',
                          hintText: 'ejemplo@correo.com',
                          prefixIcon: Icon(Icons.email_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 20),
                      ListTile(
                        leading: const Icon(
                          Icons.cake_rounded,
                          color: OquaColors.aqua,
                        ),
                        title: Text(
                          _fechaNacimiento == null
                              ? 'Fecha de Nacimiento (Opcional)'
                              : 'Nacimiento: ${DateFormat('dd/MM/yyyy').format(_fechaNacimiento!)}',
                        ),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onTap: () async {
                          final f = await showDatePicker(
                            context: context,
                            initialDate: DateTime(2000),
                            firstDate: DateTime(1920),
                            lastDate: DateTime.now(),
                          );
                          if (f != null) {
                            setState(() => _fechaNacimiento = f);
                          }
                        },
                      ),
                      const SizedBox(height: 40),
                      const Text(
                        '2. Área Médica y de Emergencias (Opcional)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.petrol,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _contactoEmergenciaController,
                        decoration: const InputDecoration(
                          labelText: 'Contacto de Emergencia (Opcional)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.heart_broken_rounded),
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _contactoEmergencia2Controller,
                        decoration: const InputDecoration(
                          labelText: 'Contacto de Emergencia 2 (Opcional)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.phone_in_talk_rounded),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border.all(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            OquaButton(
                              label: 'Adjuntar Apto Físico',
                              icon: Icons.cloud_upload_rounded,
                              expand: false,
                              onPressed: _seleccionarApto,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _aptoNombre ??
                                    'Ningún archivo cargado (PDF o Imagen)',
                                style: TextStyle(
                                  color: _aptoNombre != null
                                      ? OquaColors.textPrimary
                                      : OquaColors.textSecondary,
                                  fontSize: 13,
                                  fontWeight: _aptoNombre != null
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border.all(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            OquaButton(
                              label: 'Adjuntar Ficha Administrativa',
                              icon: Icons.folder_copy_rounded,
                              outlined: true,
                              expand: false,
                              onPressed: _seleccionarFichaAdministrativa,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _fichaAdminNombre ??
                                    'Ningún archivo cargado (PDF o Imagen)',
                                style: TextStyle(
                                  color: _fichaAdminNombre != null
                                      ? OquaColors.textPrimary
                                      : OquaColors.textSecondary,
                                  fontSize: 13,
                                  fontWeight: _fichaAdminNombre != null
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      ListTile(
                        leading: const Icon(
                          Icons.verified_user_rounded,
                          color: OquaColors.warning,
                        ),
                        title: Text(
                          _vencimientoApto == null
                              ? 'Vencimiento del Apto (Por defecto 1 año)'
                              : 'Vence el: ${DateFormat('dd/MM/yyyy').format(_vencimientoApto!)}',
                        ),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onTap: () async {
                          final f = await showDatePicker(
                            context: context,
                            initialDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 730),
                            ),
                          );
                          if (f != null) {
                            setState(() => _vencimientoApto = f);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      ListTile(
                        leading: const Icon(
                          Icons.coronavirus_rounded,
                          color: OquaColors.petrol,
                        ),
                        title: Text(
                          _vencimientoPediculosisMicosis == null
                              ? 'Vencimiento Revisión Pediculosis/Micosis (Por defecto 6 meses)'
                              : 'Vence el: ${DateFormat('dd/MM/yyyy').format(_vencimientoPediculosisMicosis!)}',
                        ),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onTap: () async {
                          final f = await showDatePicker(
                            context: context,
                            initialDate: DateTime.now().add(
                              const Duration(days: 182),
                            ),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 730),
                            ),
                          );
                          if (f != null) {
                            setState(
                              () => _vencimientoPediculosisMicosis = f,
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 40),
                      const Text(
                        'Obra Social (Opcional)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.petrol,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _obraSocialNombreController,
                        decoration: const InputDecoration(
                          labelText: 'Obra Social',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.local_hospital_rounded),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _obraSocialNumeroController,
                              decoration: const InputDecoration(
                                labelText: 'N° de Afiliado',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              controller: _obraSocialPlanController,
                              decoration: const InputDecoration(
                                labelText: 'Plan (Opcional)',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.assignment_outlined),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

                final Widget panelDeportivo = OquaCard(
                  padding: EdgeInsets.all(esMovil ? 20 : 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '3. Asignación Deportiva (Opcional)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.petrol,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Un socio puede practicar más de un deporte: agregá uno por cada actividad, con sus propios días y horarios.',
                        style: TextStyle(fontSize: 13, color: OquaColors.textMuted),
                      ),
                      const SizedBox(height: 20),
                      ..._asignaciones.asMap().entries.map(
                        (entry) =>
                            _buildCardAsignacionDeportiva(entry.key, entry.value),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => setState(
                            () => _asignaciones.add(_AsignacionFormState()),
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Agregar otro deporte'),
                        ),
                      ),

                      const SizedBox(height: 32),
                      const Divider(),
                      const SizedBox(height: 16),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            '4. Convenio Escolar / Arancel Especial',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: OquaColors.petrol,
                            ),
                          ),
                          Switch(
                            value: _esEstudianteEscuela,
                            activeColor: OquaColors.aqua,
                            onChanged: (val) =>
                                setState(() => _esEstudianteEscuela = val),
                          ),
                        ],
                      ),
                      if (_esEstudianteEscuela) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _colegioController,
                          decoration: const InputDecoration(
                            labelText: 'Escuela / Colegio / Institución',
                            hintText: 'Ej: Escuela San José',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.school_rounded),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _gradoAnioController,
                                decoration: const InputDecoration(
                                  labelText: 'Grado / Año',
                                  hintText: 'Ej: 4to Grado A',
                                  border: OutlineInputBorder(),
                                  prefixIcon: Icon(Icons.class_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: _descuentoPorcentajeController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: '% Descuento Cuota',
                                  suffixText: '%',
                                  border: OutlineInputBorder(),
                                  prefixIcon: Icon(Icons.percent_rounded),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 32),
                      const Divider(),
                      const SizedBox(height: 16),
                      const Text(
                        '5. Promoción de Ingreso (opcional)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.petrol,
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<PromocionIngresoModel?>(
                        initialValue: _promoSeleccionada,
                        decoration: const InputDecoration(
                          labelText: 'Promoción a aplicar',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.celebration_rounded),
                        ),
                        items: [
                          const DropdownMenuItem<PromocionIngresoModel?>(
                            value: null,
                            child: Text('Ninguna'),
                          ),
                          ..._promosDisponibles.map(
                            (p) => DropdownMenuItem<PromocionIngresoModel?>(
                              value: p,
                              child: Text(
                                '${p.nombre} (${p.descuentoPorcentaje.toStringAsFixed(0)}%'
                                '${p.matriculaBonificada ? ", matrícula bonificada" : ""})',
                              ),
                            ),
                          ),
                        ],
                        onChanged: (val) =>
                            setState(() => _promoSeleccionada = val),
                      ),
                      if (_promosDisponibles.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'No hay promociones configuradas — se pueden crear '
                            'desde el menú "Promociones de Ingreso".',
                            style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                          ),
                        ),

                      const SizedBox(height: 40),
                      OquaButton(
                        label: 'Guardar Socio',
                        icon: Icons.save_rounded,
                        loading: _guardando,
                        onPressed: _guardarSocio,
                      ),
                    ],
                  ),
                );

                return SingleChildScrollView(
                  padding: EdgeInsets.all(esMovil ? 16 : 40),
                  child: Form(
                    key: _formKey,
                    child: esMovil
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              panelDatosPersonales,
                              const SizedBox(height: 24),
                              panelDeportivo,
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 2, child: panelDatosPersonales),
                              const SizedBox(width: 40),
                              Expanded(flex: 2, child: panelDeportivo),
                            ],
                          ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
