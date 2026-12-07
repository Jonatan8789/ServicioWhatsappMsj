import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../services/auditoria_service.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class ConfiguracionFiscalPage extends StatefulWidget {
  // Permite abrir la pantalla directo en una pestaña puntual (ej. el
  // "WhatsApp Pádel" del menú de Pádel, que quiere entrar derecho a los
  // interruptores de notificaciones sin pasar por ARCA/Mercado Pago).
  final int pestanaInicial;

  const ConfiguracionFiscalPage({Key? key, this.pestanaInicial = 0})
      : super(key: key);

  @override
  State<ConfiguracionFiscalPage> createState() =>
      _ConfiguracionFiscalPageState();
}

class _ConfiguracionFiscalPageState extends State<ConfiguracionFiscalPage>
    with SingleTickerProviderStateMixin {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late TabController _tabController;

  // 🏛️ CONTROLES AFIP / ARCA
  final _cuitArcaCtrl = TextEditingController();
  final _ptoVentaArcaCtrl = TextEditingController();
  final _alicuotaIvaCtrl = TextEditingController(text: '21');
  int _comprobanteTipoArca = 11; // 11 = C, 1 = A, 6 = B
  bool _modoProduccionArca = false;
  bool _cargandoArca = true;
  bool _probandoArca = false;

  // 💳 CONTROLES MERCADO PAGO
  final _accessTokenMpCtrl = TextEditingController();
  final _publicKeyMpCtrl = TextEditingController();
  bool _modoProduccionMp = false;
  bool _cargandoMp = true;

  // 🏦 QR INTEROPERABLE (MODO / bancos) — alta única de Tienda+Caja en MP.
  final _nombreTiendaQrCtrl = TextEditingController(text: 'OQUA Club Deportivo');
  final _streetNameQrCtrl = TextEditingController();
  final _streetNumberQrCtrl = TextEditingController();
  final _cityNameQrCtrl = TextEditingController();
  final _stateNameQrCtrl = TextEditingController();
  final _latitudeQrCtrl = TextEditingController();
  final _longitudeQrCtrl = TextEditingController();
  String? _posExternalIdQr;
  bool _configurandoQr = false;

  // 📧 CONTROLES EMAIL (Resend) — reenvío de comprobantes por mail desde el
  // Explorador de Ventas (functions/index.js: enviarComprobantePorEmail).
  final _resendApiKeyCtrl = TextEditingController();
  final _resendFromEmailCtrl = TextEditingController();
  bool _cargandoEmail = true;

  // 📲 CONTROLES WHATSAPP (destino de las notificaciones a "el admin")
  final _telefonoAdminWhatsappCtrl = TextEditingController();
  bool _cargandoWhatsapp = true;
  bool _recordatoriosActivos = false;
  bool _guardandoToggleRecordatorios = false;

  // 🎾 Interruptores de WhatsApp específicos de pádel (Fase 5): clases,
  // turno fijo, partido abierto y aviso de recibo de pago — todos default
  // apagados, mismo criterio de seguridad que 'recordatoriosActivos'.
  bool _notifClasesPadelActivo = false;
  bool _notifTurnoFijoActivo = false;
  bool _notifPartidoAbiertoActivo = false;
  bool _notifPagoConfirmadoActivo = false;
  bool _guardandoToggleNotifPadel = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.pestanaInicial,
    );
    _cargarConfiguracionArca();
    _cargarConfiguracionMP();
    _cargarConfiguracionWhatsapp();
    _cargarConfiguracionEmail();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _cuitArcaCtrl.dispose();
    _ptoVentaArcaCtrl.dispose();
    _alicuotaIvaCtrl.dispose();
    _accessTokenMpCtrl.dispose();
    _publicKeyMpCtrl.dispose();
    _nombreTiendaQrCtrl.dispose();
    _streetNameQrCtrl.dispose();
    _streetNumberQrCtrl.dispose();
    _cityNameQrCtrl.dispose();
    _stateNameQrCtrl.dispose();
    _latitudeQrCtrl.dispose();
    _longitudeQrCtrl.dispose();
    _telefonoAdminWhatsappCtrl.dispose();
    _resendApiKeyCtrl.dispose();
    _resendFromEmailCtrl.dispose();
    super.dispose();
  }

  // =========================================================================
  // 📲 LÓGICA WHATSAPP (teléfono de administrador)
  // =========================================================================
  Future<void> _cargarConfiguracionWhatsapp() async {
    try {
      final doc = await _firestore
          .collection('configuraciones_fiscales')
          .doc('whatsapp_reglas')
          .get();
      if (doc.exists) {
        final datos = doc.data()!;
        _telefonoAdminWhatsappCtrl.text = (datos['telefonoAdmin'] ?? '').toString();
        _recordatoriosActivos = datos['recordatoriosActivos'] == true;
        _notifClasesPadelActivo = datos['notifClasesPadelActivo'] == true;
        _notifTurnoFijoActivo = datos['notifTurnoFijoActivo'] == true;
        _notifPartidoAbiertoActivo = datos['notifPartidoAbiertoActivo'] == true;
        _notifPagoConfirmadoActivo = datos['notifPagoConfirmadoActivo'] == true;
      }
    } catch (e) {
      print("Error cargando WhatsApp: $e");
    } finally {
      setState(() => _cargandoWhatsapp = false);
    }
  }

  // 🔌 Se guarda aparte del botón "Guardar WhatsApp" para que prender/apagar
  // sea inmediato (sin tener que tocar el teléfono ni apretar guardar), y
  // con merge:true para no pisar el resto de la config al cambiarlo.
  Future<void> _cambiarToggleRecordatorios(bool valor) async {
    setState(() => _guardandoToggleRecordatorios = true);
    try {
      await _firestore
          .collection('configuraciones_fiscales')
          .doc('whatsapp_reglas')
          .set({'recordatoriosActivos': valor}, SetOptions(merge: true));
      if (mounted) setState(() => _recordatoriosActivos = valor);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _guardandoToggleRecordatorios = false);
    }
  }

  // 🎾 Mismo criterio que _cambiarToggleRecordatorios: inmediato y con
  // merge:true, un solo método genérico para los 4 interruptores de pádel
  // en vez de repetirlo 4 veces.
  Future<void> _cambiarToggleNotifPadel(String campo, bool valor) async {
    setState(() => _guardandoToggleNotifPadel = true);
    try {
      await _firestore
          .collection('configuraciones_fiscales')
          .doc('whatsapp_reglas')
          .set({campo: valor}, SetOptions(merge: true));
      if (mounted) {
        setState(() {
          switch (campo) {
            case 'notifClasesPadelActivo':
              _notifClasesPadelActivo = valor;
              break;
            case 'notifTurnoFijoActivo':
              _notifTurnoFijoActivo = valor;
              break;
            case 'notifPartidoAbiertoActivo':
              _notifPartidoAbiertoActivo = valor;
              break;
            case 'notifPagoConfirmadoActivo':
              _notifPagoConfirmadoActivo = valor;
              break;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _guardandoToggleNotifPadel = false);
    }
  }

  Future<void> _guardarConfiguracionWhatsapp() async {
    try {
      await _firestore
          .collection('configuraciones_fiscales')
          .doc('whatsapp_reglas')
          .set({
            'telefonoAdmin': _telefonoAdminWhatsappCtrl.text.trim(),
            'ultimaActualizacion': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
      await registrarAuditoria(
        accion: 'guardar_configuracion_whatsapp',
        entidad: 'configuraciones_fiscales',
        entidadId: 'whatsapp_reglas',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text('✅ Teléfono de WhatsApp guardado correctamente.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('❌ Error al guardar WhatsApp: $e'),
          ),
        );
      }
    }
  }

  // =========================================================================
  // 🏛️ LÓGICA ARCA / AFIP
  // =========================================================================
  Future<void> _cargarConfiguracionArca() async {
    try {
      final doc = await _firestore
          .collection('configuraciones_fiscales')
          .doc('arca_reglas')
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        _cuitArcaCtrl.text = (data['cuit'] ?? '').toString();
        _ptoVentaArcaCtrl.text = (data['puntoVenta'] ?? '1').toString();
        _comprobanteTipoArca = data['comprobanteTipo'] ?? 11;
        _modoProduccionArca = data['modoProduccion'] ?? false;
        _alicuotaIvaCtrl.text = (data['alicuotaIvaPorcentaje'] ?? 21)
            .toString();
      }
    } catch (e) {
      print("Error cargando ARCA: $e");
    } finally {
      setState(() => _cargandoArca = false);
    }
  }

  Future<void> _guardarConfiguracionArca() async {
    try {
      await _firestore
          .collection('configuraciones_fiscales')
          .doc('arca_reglas')
          .set({
            'cuit': int.tryParse(_cuitArcaCtrl.text.trim()) ?? 0,
            'puntoVenta': int.tryParse(_ptoVentaArcaCtrl.text.trim()) ?? 1,
            'comprobanteTipo': _comprobanteTipoArca,
            'modoProduccion': _modoProduccionArca,
            'alicuotaIvaPorcentaje':
                double.tryParse(_alicuotaIvaCtrl.text.trim()) ?? 21,
            'ultimaActualizacion': FieldValue.serverTimestamp(),
          });
      // 📋 No se registran CUIT/credenciales en el detalle — sólo que la
      // config cambió y en qué modo, para no filtrar datos sensibles al
      // propio log de auditoría.
      await registrarAuditoria(
        accion: 'guardar_configuracion_arca',
        entidad: 'configuraciones_fiscales',
        entidadId: 'arca_reglas',
        detalle: {'modoProduccion': _modoProduccionArca},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text('✅ Parámetros de ARCA guardados correctamente.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('❌ Error al guardar ARCA: $e'),
          ),
        );
      }
    }
  }

  Future<void> _probarConexionArca() async {
    setState(() => _probandoArca = true);
    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'probarConexionArca',
      );
      final resp = await callable.call({
        'cuit': _cuitArcaCtrl.text.trim(),
        'puntoVenta': _ptoVentaArcaCtrl.text.trim(),
        'modoProduccion': _modoProduccionArca,
      });

      if (resp.data['success'] == true) {
        if (!mounted) return;
        showDialog(
          context: context,
          builder: (c) => OquaDialog(
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: OquaColors.success),
                SizedBox(width: 8),
                Text('Handshake Exitoso'),
              ],
            ),
            content: Text(
              'Conexión con los servidores de ARCA establecida.\n\nServidor App: ${resp.data['status']}\nBase de Datos: ${resp.data['dbServer']}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        throw Exception(resp.data['error']);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade900,
            content: Text('⚠️ Falló la prueba con ARCA: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _probandoArca = false);
    }
  }

  // =========================================================================
  // 💳 LÓGICA MERCADO PAGO
  // =========================================================================
  Future<void> _cargarConfiguracionMP() async {
    try {
      final doc = await _firestore
          .collection('configuraciones_fiscales')
          .doc('mp_reglas')
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        _accessTokenMpCtrl.text = data['accessToken'] ?? '';
        _publicKeyMpCtrl.text = data['publicKey'] ?? '';
        _modoProduccionMp = data['modoProduccion'] ?? false;
        _posExternalIdQr = data['posExternalIdQr'];
      }
    } catch (e) {
      print("Error cargando Mercado Pago: $e");
    } finally {
      setState(() => _cargandoMp = false);
    }
  }

  Future<void> _guardarConfiguracionMP() async {
    try {
      await _firestore
          .collection('configuraciones_fiscales')
          .doc('mp_reglas')
          .set({
            'accessToken': _accessTokenMpCtrl.text.trim(),
            'publicKey': _publicKeyMpCtrl.text.trim(),
            'modoProduccion': _modoProduccionMp,
            'ultimaActualizacion': FieldValue.serverTimestamp(),
          });
      await registrarAuditoria(
        accion: 'guardar_configuracion_mercadopago',
        entidad: 'configuraciones_fiscales',
        entidadId: 'mp_reglas',
        detalle: {'modoProduccion': _modoProduccionMp},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text('✅ Credenciales de Mercado Pago guardadas.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('❌ Error al guardar Mercado Pago: $e'),
          ),
        );
      }
    }
  }

  Future<void> _configurarQrInteroperable() async {
    final nombre = _nombreTiendaQrCtrl.text.trim();
    final calle = _streetNameQrCtrl.text.trim();
    final altura = _streetNumberQrCtrl.text.trim();
    final ciudad = _cityNameQrCtrl.text.trim();
    final provincia = _stateNameQrCtrl.text.trim();
    final lat = double.tryParse(_latitudeQrCtrl.text.trim());
    final lng = double.tryParse(_longitudeQrCtrl.text.trim());
    if (nombre.isEmpty || calle.isEmpty || altura.isEmpty || ciudad.isEmpty || provincia.isEmpty || lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text('❌ Completá nombre, calle, altura, ciudad, provincia y coordenadas válidas.'),
        ),
      );
      return;
    }
    setState(() => _configurandoQr = true);
    try {
      final resp = await FirebaseFunctions.instance
          .httpsCallable('configurarTiendaYPosMercadoPagoQR')
          .call({
            'nombreTienda': nombre,
            'streetName': calle,
            'streetNumber': altura,
            'cityName': ciudad,
            'stateName': provincia,
            'latitude': lat,
            'longitude': lng,
          });
      if (resp.data['success'] == true) {
        setState(() => _posExternalIdQr = resp.data['posExternalId']);
        await registrarAuditoria(
          accion: 'configurar_qr_interoperable_mp',
          entidad: 'configuraciones_fiscales',
          entidadId: 'mp_reglas',
          detalle: {'posExternalId': resp.data['posExternalId']},
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: Colors.green,
              content: Text('✅ Tienda y Caja QR configuradas correctamente.'),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: Colors.red, content: Text('❌ ${resp.data['error']}')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: Colors.red, content: Text('❌ Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _configurandoQr = false);
    }
  }

  // =========================================================================
  // 📧 LÓGICA EMAIL (Resend)
  // =========================================================================
  Future<void> _cargarConfiguracionEmail() async {
    try {
      final doc = await _firestore
          .collection('configuraciones_fiscales')
          .doc('email_reglas')
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        _resendApiKeyCtrl.text = data['resendApiKey'] ?? '';
        _resendFromEmailCtrl.text = data['fromEmail'] ?? '';
      }
    } catch (e) {
      print("Error cargando configuración de Email: $e");
    } finally {
      if (mounted) setState(() => _cargandoEmail = false);
    }
  }

  Future<void> _guardarConfiguracionEmail() async {
    try {
      await _firestore
          .collection('configuraciones_fiscales')
          .doc('email_reglas')
          .set({
            'resendApiKey': _resendApiKeyCtrl.text.trim(),
            'fromEmail': _resendFromEmailCtrl.text.trim(),
            'ultimaActualizacion': FieldValue.serverTimestamp(),
          });
      await registrarAuditoria(
        accion: 'guardar_configuracion_email',
        entidad: 'configuraciones_fiscales',
        entidadId: 'email_reglas',
        detalle: {'fromEmail': _resendFromEmailCtrl.text.trim()},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text('✅ Credenciales de Email guardadas.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('❌ Error al guardar Email: $e'),
          ),
        );
      }
    }
  }

  // =========================================================================
  // 🎨 INTERFAZ GRÁFICA
  // =========================================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configuración de Integraciones & Fiscalidad'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: OquaColors.aqua,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(icon: Icon(Icons.receipt_long_rounded), text: 'ARCA / AFIP'),
            Tab(icon: Icon(Icons.qr_code_2_rounded), text: 'Mercado Pago'),
            Tab(icon: Icon(Icons.chat_rounded), text: 'WhatsApp'),
            Tab(icon: Icon(Icons.email_rounded), text: 'Email'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFormularioArca(),
          _buildFormularioMercadoPago(),
          _buildFormularioWhatsapp(),
          _buildFormularioEmail(),
        ],
      ),
    );
  }

  // FORMULARIO WHATSAPP
  Widget _buildFormularioWhatsapp() {
    if (_cargandoWhatsapp) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Notificaciones por WhatsApp',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Número al que se avisa cuando un socio adjunta un comprobante de pago desde su portal (con el código de país, sin espacios ni símbolos — ej: 5491112345678).',
                        style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                      ),
                      const Divider(height: 24),
                      TextField(
                        controller: _telefonoAdminWhatsappCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Teléfono del Administrador',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.phone_android_rounded),
                        ),
                      ),
                      const SizedBox(height: 24),
                      OquaButton(
                        label: 'Guardar WhatsApp',
                        icon: Icons.save,
                        onPressed: _guardarConfiguracionWhatsapp,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _buildCardRecordatorios(),
              const SizedBox(height: 20),
              _buildCardNotificacionesPadel(),
            ],
          ),
        ),
      ),
    );
  }

  // 🎾 NOTIFICACIONES DE PÁDEL (Fase 5): clase confirmada, turno fijo
  // confirmado, eventos de partido abierto (alguien se une / se completa) y
  // aviso de recibo cuando se aprueba un pago por Mercado Pago. Cada uno es
  // un interruptor independiente, todos apagados por defecto.
  Widget _buildCardNotificacionesPadel() {
    Widget switchPadel({
      required String campo,
      required bool valor,
      required String titulo,
      required String subtitulo,
    }) {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: valor,
        activeColor: OquaColors.success,
        onChanged: _guardandoToggleNotifPadel
            ? null
            : (v) => _cambiarToggleNotifPadel(campo, v),
        title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(subtitulo, style: const TextStyle(fontSize: 11.5)),
      );
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notificaciones de Pádel',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: OquaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Avisos automáticos por WhatsApp para eventos del módulo de pádel. Cada uno se prende por separado.',
              style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
            ),
            const Divider(height: 24),
            switchPadel(
              campo: 'notifClasesPadelActivo',
              valor: _notifClasesPadelActivo,
              titulo: 'Inscripción a clase confirmada',
              subtitulo: 'Avisa al alumno cuando queda anotado en una clase de pádel.',
            ),
            switchPadel(
              campo: 'notifTurnoFijoActivo',
              valor: _notifTurnoFijoActivo,
              titulo: 'Turno fijo confirmado',
              subtitulo: 'Avisa al socio cuando se le asigna un turno fijo de cancha.',
            ),
            switchPadel(
              campo: 'notifPartidoAbiertoActivo',
              valor: _notifPartidoAbiertoActivo,
              titulo: 'Partido abierto',
              subtitulo: 'Avisa cuando alguien se une a un partido abierto y cuando se completa el cupo de 4.',
            ),
            switchPadel(
              campo: 'notifPagoConfirmadoActivo',
              valor: _notifPagoConfirmadoActivo,
              titulo: 'Aviso de recibo (pago aprobado)',
              subtitulo: 'Avisa cuando Mercado Pago aprueba un pago hecho por el propio socio desde la app.',
            ),
          ],
        ),
      ),
    );
  }

  bool _enviandoRecordatorios = false;

  // 📲 RECORDATORIOS AUTOMÁTICOS: cuota pendiente, apto médico vencido/por
  // vencer y reservas de mañana. Corren solos todos los días a las 10:00 vía
  // Cloud Function programada; este botón dispara la misma lógica al toque
  // para poder probarla sin esperar al cron.
  Future<void> _enviarRecordatoriosAhora() async {
    setState(() => _enviandoRecordatorios = true);
    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'enviarRecordatoriosManual',
      );
      final resp = await callable.call();
      if (!mounted) return;
      if (resp.data['success'] == true && resp.data['desactivado'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⏸️ El interruptor está apagado — no se mandó nada. Activalo arriba primero.'),
            backgroundColor: Colors.orange,
          ),
        );
      } else if (resp.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ Recordatorios enviados — Cuotas: ${resp.data['cuotas']}, '
              'Aptos médicos: ${resp.data['aptos']}, Reservas: ${resp.data['reservas']}.',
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _enviandoRecordatorios = false);
    }
  }

  Widget _buildCardRecordatorios() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Recordatorios Automáticos',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: OquaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Todos los días a las 10:00 se avisa solo por WhatsApp a socios con cuota pendiente, apto médico vencido o por vencer (próximos 15 días), y a quienes tengan una reserva de cancha para el día siguiente.',
              style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
            ),
            const Divider(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _recordatoriosActivos,
              activeColor: OquaColors.success,
              onChanged: _guardandoToggleRecordatorios ? null : _cambiarToggleRecordatorios,
              title: const Text(
                'Recordatorios activados',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              subtitle: Text(
                _recordatoriosActivos
                    ? 'Se están enviando mensajes reales a socios. Apagalo si todavía estás probando el sistema.'
                    : 'Apagado: no se manda ningún WhatsApp automático (ni por el cron ni por el botón de prueba de abajo). Ideal mientras el cliente prueba el sistema.',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: OquaColors.aqua,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _enviandoRecordatorios ? null : _enviarRecordatoriosAhora,
                icon: _enviandoRecordatorios
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: const Text('Enviar Recordatorios Ahora (Prueba)'),
              ),
            ),
            if (!_recordatoriosActivos)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'El botón de arriba no manda nada mientras el interruptor esté apagado.',
                  style: TextStyle(fontSize: 11, color: OquaColors.warning),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // FORMULARIO ARCA / AFIP
  Widget _buildFormularioArca() {
    if (_cargandoArca) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Facturación Electrónica ARCA',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: OquaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Asegúrese de subir los archivos .crt y .key en la carpeta de funciones del backend.',
                    style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                  ),
                  const Divider(height: 24),

                  TextField(
                    controller: _cuitArcaCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'CUIT de la Empresa / Club',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.badge),
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: _ptoVentaArcaCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Punto de Venta Autorizado (Ej: 1)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.store),
                    ),
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<int>(
                    value: _comprobanteTipoArca,
                    decoration: const InputDecoration(
                      labelText: 'Tipo Comprobante por Defecto',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.description),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 11,
                        child: Text('Factura C (Monotributo / Exento)'),
                      ),
                      DropdownMenuItem(
                        value: 6,
                        child: Text(
                          'Factura B (Resp. Inscripto a Cons. Final)',
                        ),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text(
                          'Factura A (Resp. Inscripto a Resp. Inscripto)',
                        ),
                      ),
                    ],
                    onChanged: (val) =>
                        setState(() => _comprobanteTipoArca = val!),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: _alicuotaIvaCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Alícuota de IVA (%)',
                      helperText:
                          'Sólo se usa para Factura A/B (Responsable Inscripto). Factura C nunca discrimina IVA.',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.percent_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),

                  SwitchListTile(
                    title: const Text('Modo Producción'),
                    subtitle: Text(
                      _modoProduccionArca
                          ? 'Emitiendo comprobantes legales reales'
                          : 'Entorno Homologación / Testing',
                    ),
                    value: _modoProduccionArca,
                    activeColor: OquaColors.success,
                    onChanged: (val) =>
                        setState(() => _modoProduccionArca = val),
                  ),
                  const SizedBox(height: 24),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          onPressed: _probandoArca ? null : _probarConexionArca,
                          icon: _probandoArca
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.sync),
                          label: const Text('Probar Conexión'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OquaButton(
                          label: 'Guardar ARCA',
                          icon: Icons.save,
                          onPressed: _guardarConfiguracionArca,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // FORMULARIO MERCADO PAGO
  Widget _buildFormularioMercadoPago() {
    if (_cargandoMp) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Image.network(
                        'https://http2.mlstatic.com/frontend-assets/ui-navigation/5.19.1/mercadopago/logo__large.png',
                        height: 28,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.qr_code,
                          color: Colors.blue,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Credenciales Mercado Pago',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Obtenga sus credenciales desde el panel de desarrolladores de Mercado Pago.',
                    style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                  ),
                  const Divider(height: 24),

                  TextField(
                    controller: _accessTokenMpCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Access Token (PROD_ / TEST_)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.key_rounded),
                      helperText:
                          'Requerido para generar cobros y escuchar webhooks IPN',
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: _publicKeyMpCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Public Key (Opcional)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.lock_open_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),

                  SwitchListTile(
                    title: const Text('Entorno Real / Producción'),
                    subtitle: Text(
                      _modoProduccionMp
                          ? 'Procesando pagos monetarios reales'
                          : 'Modo Sandbox / Pruebas',
                    ),
                    value: _modoProduccionMp,
                    activeColor: Colors.blue,
                    onChanged: (val) => setState(() => _modoProduccionMp = val),
                  ),
                  const SizedBox(height: 24),

                  OquaButton(
                    label: 'Guardar Credenciales MP',
                    icon: Icons.save,
                    accentColor: const Color(0xFF009EE3), // Azul oficial Mercado Pago
                    onPressed: _guardarConfiguracionMP,
                  ),
                  const Divider(height: 40),

                  Row(
                    children: [
                      const Icon(Icons.account_balance_wallet_rounded, color: OquaColors.aqua, size: 24),
                      const SizedBox(width: 10),
                      const Text(
                        'QR Interoperable (MODO / bancos)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: OquaColors.textPrimary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _posExternalIdQr != null
                        ? '✅ Configurado (Caja: $_posExternalIdQr). Ahora el cobro "QR Interoperable" acepta MODO y apps de bancos, además de Mercado Pago.'
                        : 'Alta única de Tienda y Caja en tu cuenta de Mercado Pago, necesaria para que el QR también lo pueda leer MODO u otras billeteras. Completá los datos del club y guardá.',
                    style: const TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nombreTiendaQrCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la tienda',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _streetNameQrCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Calle',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _streetNumberQrCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Altura',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _cityNameQrCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ciudad',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _stateNameQrCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Provincia',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _latitudeQrCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(
                            labelText: 'Latitud',
                            border: OutlineInputBorder(),
                            helperText: 'Ej: -34.6037 (buscá tu dirección en Google Maps)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _longitudeQrCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(
                            labelText: 'Longitud',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  OquaButton(
                    label: _posExternalIdQr != null
                        ? 'Volver a configurar QR Interoperable'
                        : 'Configurar QR Interoperable',
                    icon: Icons.account_balance_wallet_rounded,
                    loading: _configurandoQr,
                    accentColor: const Color(0xFF009EE3),
                    onPressed: _configurandoQr ? null : _configurarQrInteroperable,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // FORMULARIO EMAIL (Resend)
  Widget _buildFormularioEmail() {
    if (_cargandoEmail) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.email_rounded, color: OquaColors.aqua, size: 28),
                      const SizedBox(width: 12),
                      const Text(
                        'Envío de comprobantes por Email (Resend)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: OquaColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Creá una cuenta gratuita en resend.com, verificá un dominio '
                    'remitente (o usá uno de prueba) y pegá acá tu API Key.',
                    style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                  ),
                  const Divider(height: 24),

                  TextField(
                    controller: _resendApiKeyCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Resend API Key (re_...)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.key_rounded),
                      helperText: 'Panel de Resend → API Keys',
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: _resendFromEmailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email remitente (ej: comprobantes@tudominio.com)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                      helperText: 'Debe pertenecer a un dominio verificado en Resend',
                    ),
                  ),
                  const SizedBox(height: 24),

                  OquaButton(
                    label: 'Guardar Credenciales Email',
                    icon: Icons.save,
                    accentColor: OquaColors.aqua,
                    onPressed: _guardarConfiguracionEmail,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
