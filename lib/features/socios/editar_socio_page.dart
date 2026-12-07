import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'socio_model.dart';
import 'asignacion_deportiva_model.dart';
import 'bloque_horario_model.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

/// Un (día, bloque horario) dentro de una [_AsignacionFormState] en edición.
class _HorarioFormState {
  String? dia;
  String? idBloqueHorario;
}

/// Estado de edición de una "card" de deporte en el formulario. Se convierte
/// en un [AsignacionDeportivaModel] recién al guardar.
class _AsignacionFormState {
  // Preserva el id original de la asignación entre guardados sucesivos (no
  // se regenera cada vez) para que las claves de facturación/créditos que
  // dependen de él (`socioId_asignacionId`, doc de créditos por deporte) se
  // mantengan estables. Queda null para una asignación recién agregada en
  // esta edición, y recién ahí el modelo le genera un id nuevo.
  String? id;
  String? deporte;
  String? frecuencia;
  bool activo = true;
  List<_HorarioFormState> horarios = [_HorarioFormState()];
}

class EditarSocioPage extends StatefulWidget {
  final SocioModel socio;
  final VoidCallback onVolver;
  final bool esAdmin;

  const EditarSocioPage({
    super.key,
    required this.socio,
    required this.onVolver,
    this.esAdmin = false,
  });

  @override
  State<EditarSocioPage> createState() => _EditarSocioPageState();
}

class _EditarSocioPageState extends State<EditarSocioPage> {
  final _formKey = GlobalKey<FormState>();
  bool _guardando = false;
  bool _cargandoConfig = true;

  late TextEditingController _dniController;
  late TextEditingController _nombreController;
  late TextEditingController _telefonoController;
  late TextEditingController _emailController;
  late TextEditingController _contactoEmergenciaController;
  late TextEditingController _contactoEmergencia2Controller;
  late TextEditingController _obraSocialNombreController;
  late TextEditingController _obraSocialNumeroController;
  late TextEditingController _obraSocialPlanController;
  late TextEditingController _numeroSocioController;

  late bool _esEstudianteEscuela;
  late TextEditingController _colegioController;
  late TextEditingController _gradoAnioController;
  late TextEditingController _descuentoPorcentajeController;

  DateTime? _fechaNacimiento;
  DateTime? _vencimientoApto;
  DateTime? _vencimientoPediculosisMicosis;

  Uint8List? _fotoBytes;
  String? _fotoNombre;
  Uint8List? _aptoBytes;
  String? _aptoNombre;
  Uint8List? _fichaAdminBytes;
  String? _fichaAdminNombre;

  List<String> _opcionesDeportes = [];
  List<String> _opcionesFrecuencia = [];
  List<BloqueHorarioModel> _opcionesHorarios = [];

  List<_AsignacionFormState> _asignaciones = [];

  final List<String> _diasSemana = [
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
    _nombreController = TextEditingController(text: widget.socio.nombre);
    _dniController = TextEditingController(text: widget.socio.dni);
    _telefonoController = TextEditingController(text: widget.socio.telefono);
    _emailController = TextEditingController();
    _contactoEmergenciaController = TextEditingController(
      text: widget.socio.contactoEmergencia,
    );
    _contactoEmergencia2Controller = TextEditingController(
      text: widget.socio.contactoEmergencia2,
    );
    _obraSocialNombreController = TextEditingController(
      text: widget.socio.obraSocialNombre,
    );
    _obraSocialNumeroController = TextEditingController(
      text: widget.socio.obraSocialNumero,
    );
    _obraSocialPlanController = TextEditingController(
      text: widget.socio.obraSocialPlan,
    );
    _numeroSocioController = TextEditingController(
      text: widget.socio.numeroSocio,
    );

    _esEstudianteEscuela = widget.socio.esEstudianteEscuela;
    _colegioController = TextEditingController(
      text: widget.socio.colegioInstitucion ?? '',
    );
    _gradoAnioController = TextEditingController(
      text: widget.socio.gradoAnio ?? '',
    );
    _descuentoPorcentajeController = TextEditingController(
      text: widget.socio.descuentoEscolarPorcentaje.toStringAsFixed(0),
    );

    _fechaNacimiento = widget.socio.fechaNacimiento;
    _vencimientoApto = widget.socio.vencimientoAptoMedico;
    _vencimientoPediculosisMicosis =
        widget.socio.vencimientoPediculosisMicosis;

    _asignaciones = widget.socio.asignacionesDeportivas.isNotEmpty
        ? widget.socio.asignacionesDeportivas
              .map(
                (a) => _AsignacionFormState()
                  ..id = a.id
                  ..deporte = a.deporte
                  ..frecuencia = a.frecuencia
                  ..activo = a.activo
                  ..horarios = a.horarios.isNotEmpty
                      ? a.horarios
                            .map(
                              (h) => _HorarioFormState()
                                ..dia = h.dia
                                ..idBloqueHorario = h.idBloqueHorario,
                            )
                            .toList()
                      : [_HorarioFormState()],
              )
              .toList()
        : [_AsignacionFormState()];

    _cargarDatosSocioYConfig();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _dniController.dispose();
    _telefonoController.dispose();
    _emailController.dispose();
    _contactoEmergenciaController.dispose();
    _contactoEmergencia2Controller.dispose();
    _obraSocialNombreController.dispose();
    _obraSocialNumeroController.dispose();
    _obraSocialPlanController.dispose();
    _numeroSocioController.dispose();
    _colegioController.dispose();
    _gradoAnioController.dispose();
    _descuentoPorcentajeController.dispose();
    super.dispose();
  }

  Future<void> _cargarDatosSocioYConfig() async {
    try {
      final docSocio = await FirebaseFirestore.instance
          .collection('socios')
          .doc(widget.socio.id)
          .get();
      if (docSocio.exists && docSocio.data() != null) {
        final dataSocio = docSocio.data()!;
        _emailController.text = dataSocio['email'] ?? '';
      }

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

  // 🚨 Antes no había límite de tamaño para foto/apto médico.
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

  // 🚨 Antes devolvía '' en error — indistinguible de "subida exitosa a un
  // archivo vacío" para el llamador, que terminaba pisando la URL buena
  // existente con ''. Ahora null en error hace explícito el fallo.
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

  // 🚨 Reemplazar una foto/apto nunca borraba el archivo anterior en Storage
  // — cada actualización dejaba un huérfano permanente. Best-effort: si la
  // URL vieja no es una referencia válida de Storage (dato legacy/externo),
  // simplemente no hace nada.
  Future<void> _borrarArchivoAnterior(String urlVieja) async {
    if (urlVieja.isEmpty) return;
    try {
      await FirebaseStorage.instance.refFromURL(urlVieja).delete();
    } catch (e) {
      debugPrint('No se pudo borrar el archivo anterior ($urlVieja): $e');
    }
  }

  Future<void> _actualizarSocio() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _guardando = true);

    try {
      String fotoUrlFinal = widget.socio.fotoUrl;
      String aptoUrlFinal = widget.socio.aptoUrl;
      String fichaAdminUrlFinal = widget.socio.fichaAdministrativaUrl;
      bool fotoFallo = false;
      bool aptoFallo = false;
      bool fichaAdminFallo = false;
      final dni = _dniController.text.trim();

      // 🔢 Edición de N° de Socio sólo para admin — chequeo blando (aviso,
      // no bloqueo: el relevamiento no encontró ninguna parte del sistema
      // que dependa de que sea único, pero es un dato sensible para el
      // staff así que vale la pena avisar antes de pisarlo).
      final nuevoNumeroSocio = widget.esAdmin
          ? _numeroSocioController.text.trim()
          : widget.socio.numeroSocio;
      if (widget.esAdmin &&
          nuevoNumeroSocio.isNotEmpty &&
          nuevoNumeroSocio != widget.socio.numeroSocio) {
        final colision = await FirebaseFirestore.instance
            .collection('socios')
            .where('numeroSocio', isEqualTo: nuevoNumeroSocio)
            .limit(1)
            .get();
        final yaExisteEnOtroSocio =
            colision.docs.isNotEmpty && colision.docs.first.id != widget.socio.id;
        if (yaExisteEnOtroSocio && mounted) {
          final continuar = await showDialog<bool>(
            context: context,
            builder: (ctx) => OquaDialog(
              title: const Text('N° de Socio ya utilizado'),
              content: Text(
                'El N° "$nuevoNumeroSocio" ya está asignado a otro socio '
                '(${colision.docs.first.data()['nombre'] ?? 'sin nombre'}). '
                '¿Guardar de todas formas?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Guardar igual'),
                ),
              ],
            ),
          );
          if (continuar != true) {
            setState(() => _guardando = false);
            return;
          }
        }
      }

      if (_fotoBytes != null && _fotoNombre != null) {
        final resultado = await _subirArchivo(
          _fotoBytes!,
          'socios/fotos',
          dni.isEmpty ? 'foto' : dni,
          _fotoNombre!,
        );
        if (resultado != null) {
          await _borrarArchivoAnterior(widget.socio.fotoUrl);
          fotoUrlFinal = resultado;
        } else {
          fotoFallo = true; // 🚨 conserva fotoUrlFinal = widget.socio.fotoUrl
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
          await _borrarArchivoAnterior(widget.socio.aptoUrl);
          aptoUrlFinal = resultado;
        } else {
          aptoFallo = true; // 🚨 conserva aptoUrlFinal = widget.socio.aptoUrl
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
          await _borrarArchivoAnterior(widget.socio.fichaAdministrativaUrl);
          fichaAdminUrlFinal = resultado;
        } else {
          fichaAdminFallo = true;
        }
      }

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
            id: a.id,
            deporte: a.deporte!,
            frecuencia: a.frecuencia ?? 'Sin Especificar',
            horarios: horarios,
            activo: a.activo,
          ),
        );
      }
      final mirror = mirrorDeportivoDesdeAsignaciones(asignacionesFinal);

      final socioActualizado = SocioModel(
        id: widget.socio.id,
        numeroSocio: nuevoNumeroSocio.isNotEmpty
            ? nuevoNumeroSocio
            : widget.socio.numeroSocio,
        nombre: _nombreController.text.trim(),
        dni: dni,
        telefono: numLimpio,
        fotoUrl: fotoUrlFinal,
        aptoUrl: aptoUrlFinal,
        fichaAdministrativaUrl: fichaAdminUrlFinal,
        fechaAlta: widget.socio.fechaAlta,
        activo: widget.socio.activo,
        matriculaAlDia: widget.socio.matriculaAlDia,
        fechaPagoMatricula: widget.socio.fechaPagoMatricula,
        ultimoMesPago: widget.socio.ultimoMesPago,
        mesesCubiertosHasta: widget.socio.mesesCubiertosHasta,
        huellaHash: widget.socio.huellaHash,
        huellasHashes: widget.socio.huellasHashes,
        grupoFamiliarId: widget.socio.grupoFamiliarId,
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
        asignacionesDeportivas: asignacionesFinal,
        deporte: mirror.deporte.isEmpty ? 'Socio Natatorio' : mirror.deporte,
        frecuencia: mirror.frecuencia.isEmpty
            ? 'Sin Especificar'
            : mirror.frecuencia,
        dias: mirror.dias,
        idBloqueHorario: mirror.idBloqueHorario,
        saldoCuentaCorriente: widget.socio.saldoCuentaCorriente,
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
        // 🚨 Esta pantalla no tiene UI para tocar la promo de ingreso (se
        // asigna una sola vez en Alta) — hay que pasarla tal cual para no
        // perderla en cada edición normal del socio.
        descuentoIngresoPorcentaje: widget.socio.descuentoIngresoPorcentaje,
        descuentoIngresoHasta: widget.socio.descuentoIngresoHasta,
        promoIngresoNombre: widget.socio.promoIngresoNombre,
      );

      final mapData = socioActualizado.toFirestore();
      mapData['email'] = _emailController.text.trim().toLowerCase();

      await FirebaseFirestore.instance
          .collection('socios')
          .doc(widget.socio.id)
          .update(mapData);

      if (mounted) {
        if (fotoFallo || aptoFallo || fichaAdminFallo) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Datos actualizados, pero ${[if (fotoFallo) 'la foto', if (aptoFallo) 'el apto médico', if (fichaAdminFallo) 'la ficha administrativa'].join(' y ')} no se pudo subir — se conservó el archivo anterior. Reintentá más tarde.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('¡Datos actualizados correctamente!'),
              backgroundColor: Colors.green,
            ),
          );
        }
        widget.onVolver();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al actualizar socio: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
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
                    color: OquaColors.aqua,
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
            value: _opcionesDeportes.contains(asign.deporte)
                ? asign.deporte
                : null,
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
            value: _opcionesFrecuencia.contains(asign.frecuencia)
                ? asign.frecuencia
                : null,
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
                      value: _diasSemana.contains(horario.dia)
                          ? horario.dia
                          : null,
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
                      value:
                          _opcionesHorarios.any(
                            (h) => h.id == horario.idBloqueHorario,
                          )
                          ? horario.idBloqueHorario
                          : null,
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
                // 📱 En pantallas angostas el título con el nombre del socio
                // no entra completo junto al botón de volver: se recorta en
                // vez de desbordar.
                Expanded(
                  child: Text(
                    'Modificar Socio: ${widget.socio.nombre}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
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

                final Widget panelDatosPersonales = Container(
                  padding: EdgeInsets.all(esMovil ? 20 : 32),
                  decoration: BoxDecoration(
                    color: OquaColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1. Datos Personales',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.aqua,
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
                                  : (widget.socio.fotoUrl.isNotEmpty
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              65,
                                            ),
                                            child: CachedNetworkImage(
                                              imageUrl: widget.socio.fotoUrl,
                                              width: 130,
                                              height: 130,
                                              fit: BoxFit.cover,
                                              placeholder: (context, url) =>
                                                  const CircularProgressIndicator(
                                                    color: OquaColors.aqua,
                                                  ),
                                              errorWidget: (_, __, ___) =>
                                                  const Icon(
                                                    Icons.person_rounded,
                                                    size: 60,
                                                    color: OquaColors.textSecondary,
                                                  ),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.person_rounded,
                                            size: 60,
                                            color: OquaColors.textSecondary,
                                          )),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: CircleAvatar(
                                backgroundColor: OquaColors.aqua,
                                radius: 20,
                                child: IconButton(
                                  icon: const Icon(
                                    Icons.edit_rounded,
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

                      // 🔢 N° de Socio: sólo el admin puede corregirlo (ej.
                      // un alta nueva que en realidad ya tenía un número
                      // legacy asignado). El resto del staff lo ve fijo.
                      if (widget.esAdmin)
                        TextFormField(
                          controller: _numeroSocioController,
                          decoration: const InputDecoration(
                            labelText: 'N° de Socio',
                            helperText:
                                'Editable sólo por admin — usar con cuidado.',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                        )
                      else
                        ListTile(
                          leading: const Icon(
                            Icons.badge_outlined,
                            color: OquaColors.textSecondary,
                          ),
                          title: Text('N° de Socio: ${widget.socio.numeroSocio}'),
                          shape: RoundedRectangleBorder(
                            side: BorderSide(color: OquaColors.surfaceBorder),
                            borderRadius: BorderRadius.circular(8),
                          ),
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
                            initialDate: _fechaNacimiento ?? DateTime(2000),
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
                          color: OquaColors.aqua,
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
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: OquaColors.deepTeal,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.cloud_upload_rounded),
                              label: const Text('Reemplazar Apto Físico'),
                              onPressed: _seleccionarApto,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _aptoNombre ??
                                    (widget.socio.aptoUrl.isNotEmpty
                                        ? 'Certificado previo cargado'
                                        : 'Sin archivo'),
                                style: TextStyle(
                                  color:
                                      (_aptoNombre != null ||
                                          widget.socio.aptoUrl.isNotEmpty)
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
                            // 🚨 Antes no había forma de ver el
                            // certificado ya cargado sin volver a la
                            // ficha del socio.
                            if (_aptoNombre == null &&
                                widget.socio.aptoUrl.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => launchUrl(
                                  Uri.parse(widget.socio.aptoUrl),
                                  mode: LaunchMode.externalApplication,
                                ),
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  size: 18,
                                ),
                                label: const Text('Ver'),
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
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: OquaColors.deepTeal,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.folder_copy_rounded),
                              label: const Text('Reemplazar Ficha Administrativa'),
                              onPressed: _seleccionarFichaAdministrativa,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _fichaAdminNombre ??
                                    (widget.socio.fichaAdministrativaUrl.isNotEmpty
                                        ? 'Ficha previa cargada'
                                        : 'Sin archivo'),
                                style: TextStyle(
                                  color:
                                      (_fichaAdminNombre != null ||
                                          widget.socio.fichaAdministrativaUrl
                                              .isNotEmpty)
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
                            if (_fichaAdminNombre == null &&
                                widget.socio.fichaAdministrativaUrl.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => launchUrl(
                                  Uri.parse(widget.socio.fichaAdministrativaUrl),
                                  mode: LaunchMode.externalApplication,
                                ),
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  size: 18,
                                ),
                                label: const Text('Ver'),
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
                              ? 'Vencimiento del Apto'
                              : 'Vence el: ${DateFormat('dd/MM/yyyy').format(_vencimientoApto!)}',
                        ),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onTap: () async {
                          final f = await showDatePicker(
                            context: context,
                            initialDate: _vencimientoApto ?? DateTime.now(),
                            firstDate: DateTime.now().subtract(
                              const Duration(days: 365),
                            ),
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
                          color: OquaColors.aqua,
                        ),
                        title: Text(
                          _vencimientoPediculosisMicosis == null
                              ? 'Vencimiento Revisión Pediculosis/Micosis'
                              : 'Vence el: ${DateFormat('dd/MM/yyyy').format(_vencimientoPediculosisMicosis!)}',
                        ),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onTap: () async {
                          final f = await showDatePicker(
                            context: context,
                            initialDate:
                                _vencimientoPediculosisMicosis ??
                                DateTime.now(),
                            firstDate: DateTime.now().subtract(
                              const Duration(days: 365),
                            ),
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
                          color: OquaColors.aqua,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _obraSocialNombreController,
                        decoration: const InputDecoration(
                          labelText: 'Obra Social',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.local_hospital_outlined),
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
                                prefixIcon: Icon(Icons.list_alt_rounded),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

                final Widget panelDeportivo = Container(
                  padding: EdgeInsets.all(esMovil ? 20 : 32),
                  decoration: BoxDecoration(
                    color: OquaColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '3. Asignación Deportiva (Opcional)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.aqua,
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
                            'Convenio Escolar / Arancel Especial',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: OquaColors.aqua,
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
                            labelText: 'Escuela / Colegio',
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
                                  border: OutlineInputBorder(),
                                  suffixText: '%',
                                  prefixIcon: Icon(Icons.percent_rounded),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 40),
                      OquaButton(
                        label: 'Guardar Cambios',
                        icon: Icons.check_circle_rounded,
                        loading: _guardando,
                        onPressed: _actualizarSocio,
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
