import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart' as cloud_functions;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/oqua_colors.dart';
import '../theme/oqua_widgets.dart';

/// Diálogo de cobro real por Mercado Pago — genera una preferencia de
/// Checkout Pro (vía la Cloud Function `crearCobroMercadoPago`, que fija el
/// monto leyendo el documento real en Firestore, nunca confiando en lo que
/// mande el cliente) y espera la confirmación de `webhookMercadoPago` (que
/// valida el pago contra la API de MP) antes de dar el cobro por
/// verificado. Compartido entre todas las pantallas que cobran (POS,
/// reservas de cancha, cuotas, torneos) para no duplicar esta lógica.
///
/// [ruta] es la ruta completa del documento ya creado en Firestore (sirve
/// tanto para colecciones planas — 'ventas_buffet/ventaId' — como para
/// subcolecciones — 'socios/socioId/cuenta_corriente/movId'). [campoMonto]
/// es el nombre del campo numérico a cobrar en ese documento (por defecto
/// 'total'); [campoMedioPago] es el campo de texto que se pisa con
/// 'Mercado Pago (QR)' una vez confirmado (por defecto 'medio_pago').
///
/// [ruta] puede omitirse cuando [cloudFunction] es
/// 'crearCobroMercadoPagoSocio' (pago self-service iniciado por el propio
/// socio desde su dashboard): esa función nunca confía en una ruta que
/// mande el cliente, la resuelve y valida ella misma a partir del usuario
/// autenticado, y la devuelve en la respuesta — [parametrosExtra] es donde
/// va el `tipo` ('cuota' | 'reserva_cancha') y, para reservas, el
/// `reservaId`.
Future<void> mostrarDialogoCobroMercadoPago(
  BuildContext context, {
  String? ruta,
  required String concepto,
  String campoMonto = 'total',
  String campoMedioPago = 'medio_pago',
  String cloudFunction = 'crearCobroMercadoPago',
  Map<String, dynamic> parametrosExtra = const {},
}) async {
  String? initPoint;
  String? errorMp;
  String? rutaConfirmada = ruta;
  bool generando = true;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        if (generando && initPoint == null && errorMp == null) {
          cloud_functions.FirebaseFunctions.instance
              .httpsCallable(cloudFunction)
              .call({
                if (ruta != null) 'ruta': ruta,
                'campoMonto': campoMonto,
                'campoMedioPago': campoMedioPago,
                'concepto': concepto,
                ...parametrosExtra,
              })
              .then((resp) {
                if (!context.mounted) return;
                setModalState(() {
                  generando = false;
                  if (resp.data['success'] == true) {
                    initPoint = resp.data['initPoint'];
                    rutaConfirmada = resp.data['ruta'] ?? ruta;
                  } else {
                    errorMp = resp.data['error'] ?? 'Error desconocido.';
                  }
                });
              })
              .catchError((e) {
                if (!context.mounted) return;
                setModalState(() {
                  generando = false;
                  errorMp = e.toString();
                });
              });
        }

        return OquaDialog(
          title: const Row(
            children: [
              Icon(Icons.qr_code_2_rounded, color: OquaColors.aqua),
              SizedBox(width: 10),
              Text('Cobro con Mercado Pago'),
            ],
          ),
          content: SizedBox(
            width: 320,
            child: generando
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : errorMp != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      '⚠️ No se pudo generar el cobro: $errorMp\n\n'
                      'El comprobante ya quedó registrado — podés reintentar '
                      'el cobro o marcarlo como pagado por otro medio.',
                      style: const TextStyle(color: OquaColors.danger),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border.all(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(OquaRadius.md),
                        ),
                        child: QrImageView(
                          data: initPoint!,
                          version: QrVersions.auto,
                          size: 220,
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => launchUrl(
                          Uri.parse(initPoint!),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Abrir Link de Pago'),
                      ),
                      const SizedBox(height: 16),
                      // 🔄 Escucha en vivo el documento: el webhook lo marca
                      // 'Aprobado' apenas Mercado Pago confirma el pago.
                      StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance
                            .doc(rutaConfirmada!)
                            .snapshots(),
                        builder: (context, snap) {
                          final String estado =
                              (snap.data?.data()
                                  as Map<String, dynamic>?)?['estadoPagoMP']
                                  ?.toString() ??
                              '';
                          if (estado == 'Aprobado') {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (Navigator.canPop(ctx)) Navigator.pop(ctx);
                            });
                            return const Text(
                              '✅ ¡Pago confirmado por Mercado Pago!',
                              style: TextStyle(
                                color: OquaColors.success,
                                fontWeight: FontWeight.bold,
                              ),
                            );
                          }
                          return const Text(
                            'Esperando confirmación del pago…',
                            style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                          );
                        },
                      ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    ),
  );
}

/// Diálogo de cobro por QR INTEROPERABLE (MODO, apps de bancos, etc.) — a
/// diferencia de [mostrarDialogoCobroMercadoPago] (que genera un link de
/// Checkout Pro, sólo legible por la app de Mercado Pago), llama a la
/// Cloud Function `crearCobroMercadoPagoQR`, que usa el producto "Cobrar
/// con QR" de MP (Orders API). El string recibido en `qrData` ya es el
/// payload crudo del QR interoperable (no una URL) — se renderiza
/// directo con [QrImageView]. Requiere que la Tienda/Caja de MP ya esté
/// configurada (ver Configuración > Mercado Pago > "Configurar QR
/// Interoperable"); si no lo está, el error llega en `errorMp` igual que
/// cualquier otro.
Future<void> mostrarDialogoCobroMercadoPagoQR(
  BuildContext context, {
  required String ruta,
  required String concepto,
  String campoMonto = 'total',
  String campoMedioPago = 'medio_pago',
}) async {
  String? qrData;
  String? errorMp;
  String? rutaConfirmada = ruta;
  bool generando = true;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        if (generando && qrData == null && errorMp == null) {
          cloud_functions.FirebaseFunctions.instance
              .httpsCallable('crearCobroMercadoPagoQR')
              .call({
                'ruta': ruta,
                'campoMonto': campoMonto,
                'campoMedioPago': campoMedioPago,
                'concepto': concepto,
              })
              .then((resp) {
                if (!context.mounted) return;
                setModalState(() {
                  generando = false;
                  if (resp.data['success'] == true) {
                    qrData = resp.data['qrData'];
                    rutaConfirmada = resp.data['ruta'] ?? ruta;
                  } else {
                    errorMp = resp.data['error'] ?? 'Error desconocido.';
                  }
                });
              })
              .catchError((e) {
                if (!context.mounted) return;
                setModalState(() {
                  generando = false;
                  errorMp = e.toString();
                });
              });
        }

        return OquaDialog(
          title: const Row(
            children: [
              Icon(Icons.qr_code_2_rounded, color: OquaColors.aqua),
              SizedBox(width: 10),
              Text('Cobro con QR Interoperable'),
            ],
          ),
          content: SizedBox(
            width: 320,
            child: generando
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : errorMp != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      '⚠️ No se pudo generar el cobro: $errorMp\n\n'
                      'El comprobante ya quedó registrado — podés reintentar '
                      'el cobro o marcarlo como pagado por otro medio.',
                      style: const TextStyle(color: OquaColors.danger),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Compatible con la app de Mercado Pago, MODO y '
                        'apps de bancos adheridas.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: OquaColors.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border.all(color: OquaColors.surfaceBorder),
                          borderRadius: BorderRadius.circular(OquaRadius.md),
                        ),
                        child: QrImageView(
                          data: qrData!,
                          version: QrVersions.auto,
                          size: 220,
                        ),
                      ),
                      const SizedBox(height: 16),
                      StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance
                            .doc(rutaConfirmada!)
                            .snapshots(),
                        builder: (context, snap) {
                          final String estado =
                              (snap.data?.data()
                                  as Map<String, dynamic>?)?['estadoPagoMP']
                                  ?.toString() ??
                              '';
                          if (estado == 'Aprobado') {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (Navigator.canPop(ctx)) Navigator.pop(ctx);
                            });
                            return const Text(
                              '✅ ¡Pago confirmado por Mercado Pago!',
                              style: TextStyle(
                                color: OquaColors.success,
                                fontWeight: FontWeight.bold,
                              ),
                            );
                          }
                          return const Text(
                            'Esperando confirmación del pago…',
                            style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                          );
                        },
                      ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    ),
  );
}

/// Punto de entrada para el STAFF: antes de cobrar, deja elegir entre QR
/// (Checkout Pro — el cliente escanea con su propio celular), Posnet
/// (terminal física Point — el cliente paga con tarjeta/contactless en el
/// aparato, en el mostrador) o QR Interoperable (MODO/bancos). El flujo QR reusa
/// [mostrarDialogoCobroMercadoPago] tal cual ya estaba; sólo agrega este
/// paso previo de selección. No usar esto para pagos self-service del
/// socio (ésos siempre son QR, el socio no tiene una terminal a mano).
Future<void> mostrarSelectorCobroMercadoPago(
  BuildContext context, {
  required String ruta,
  required String concepto,
  String campoMonto = 'total',
  String campoMedioPago = 'medio_pago',
}) async {
  final modo = await showDialog<String>(
    context: context,
    builder: (ctx) => OquaDialog(
      title: const Text('¿Cómo cobrás?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.qr_code_2_rounded, color: OquaColors.aqua),
            title: const Text('QR'),
            subtitle: const Text('El cliente escanea con su celular'),
            onTap: () => Navigator.pop(ctx, 'qr'),
          ),
          ListTile(
            leading: const Icon(
              Icons.point_of_sale_rounded,
              color: OquaColors.aqua,
            ),
            title: const Text('Posnet'),
            subtitle: const Text('Tarjeta/contactless en la terminal física'),
            onTap: () => Navigator.pop(ctx, 'posnet'),
          ),
          ListTile(
            leading: const Icon(
              Icons.account_balance_wallet_rounded,
              color: OquaColors.aqua,
            ),
            title: const Text('QR Interoperable'),
            subtitle: const Text('MODO, apps de bancos u otras billeteras'),
            onTap: () => Navigator.pop(ctx, 'qr_interoperable'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
      ],
    ),
  );

  if (!context.mounted || modo == null) return;

  if (modo == 'qr') {
    await mostrarDialogoCobroMercadoPago(
      context,
      ruta: ruta,
      concepto: concepto,
      campoMonto: campoMonto,
      campoMedioPago: campoMedioPago,
    );
    return;
  }

  if (modo == 'qr_interoperable') {
    await mostrarDialogoCobroMercadoPagoQR(
      context,
      ruta: ruta,
      concepto: concepto,
      campoMonto: campoMonto,
      campoMedioPago: campoMedioPago,
    );
    return;
  }

  await _mostrarDialogoCobroPosnet(
    context,
    ruta: ruta,
    concepto: concepto,
    campoMonto: campoMonto,
    campoMedioPago: campoMedioPago,
  );
}

Future<void> _mostrarDialogoCobroPosnet(
  BuildContext context, {
  required String ruta,
  required String concepto,
  required String campoMonto,
  required String campoMedioPago,
}) async {
  List<Map<String, dynamic>>? terminales;
  String? errorCarga;
  String? terminalSeleccionado;
  bool enviando = false;
  String? errorEnvio;
  String? cobroId;
  String? rutaConfirmada;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        if (terminales == null && errorCarga == null) {
          cloud_functions.FirebaseFunctions.instance
              .httpsCallable('listarTerminalesPosnetMP')
              .call({})
              .then((resp) {
                if (!context.mounted) return;
                setModalState(() {
                  if (resp.data['success'] == true) {
                    terminales = List<Map<String, dynamic>>.from(
                      (resp.data['terminales'] as List).map(
                        (t) => Map<String, dynamic>.from(t),
                      ),
                    );
                  } else {
                    errorCarga =
                        resp.data['error'] ??
                        'No se pudieron cargar las terminales.';
                  }
                });
              })
              .catchError((e) {
                if (!context.mounted) return;
                setModalState(() => errorCarga = e.toString());
              });
        }

        Widget contenido;
        if (errorCarga != null) {
          contenido = Text(
            '⚠️ $errorCarga',
            style: const TextStyle(color: OquaColors.danger),
          );
        } else if (terminales == null) {
          contenido = const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (terminales!.isEmpty) {
          contenido = const Text(
            'No hay terminales Posnet vinculadas a la cuenta de Mercado '
            'Pago. Vinculá un dispositivo Point desde tu cuenta de MP para '
            'poder usar esta opción.',
          );
        } else if (cobroId == null) {
          contenido = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Elegí la terminal:'),
              const SizedBox(height: 8),
              ...terminales!.map(
                (t) => RadioListTile<String>(
                  value: t['id'] as String,
                  groupValue: terminalSeleccionado,
                  title: Text(t['id'] as String? ?? '-'),
                  subtitle: Text('Modo: ${t['modoOperacion'] ?? '-'}'),
                  onChanged: (v) => setModalState(() => terminalSeleccionado = v),
                ),
              ),
              if (errorEnvio != null) ...[
                const SizedBox(height: 8),
                Text(
                  '⚠️ $errorEnvio',
                  style: const TextStyle(color: OquaColors.danger),
                ),
              ],
              const SizedBox(height: 12),
              OquaButton(
                label: 'Enviar cobro a la terminal',
                loading: enviando,
                onPressed: (terminalSeleccionado == null || enviando)
                    ? null
                    : () async {
                        setModalState(() {
                          enviando = true;
                          errorEnvio = null;
                        });
                        try {
                          final resp = await cloud_functions
                              .FirebaseFunctions.instance
                              .httpsCallable('crearCobroMercadoPagoPosnet')
                              .call({
                                'ruta': ruta,
                                'campoMonto': campoMonto,
                                'campoMedioPago': campoMedioPago,
                                'concepto': concepto,
                                'terminalId': terminalSeleccionado,
                              });
                          if (!context.mounted) return;
                          setModalState(() {
                            enviando = false;
                            if (resp.data['success'] == true) {
                              cobroId = resp.data['cobroId'];
                              rutaConfirmada = resp.data['ruta'] ?? ruta;
                            } else {
                              errorEnvio =
                                  resp.data['error'] ?? 'Error desconocido.';
                            }
                          });
                        } catch (e) {
                          if (!context.mounted) return;
                          setModalState(() {
                            enviando = false;
                            errorEnvio = e.toString();
                          });
                        }
                      },
              ),
            ],
          );
        } else {
          // 🔄 Mismo patrón que el QR: escucha en vivo el documento real,
          // que el webhook de órdenes (webhookMercadoPagoOrder) marca
          // 'Aprobado' apenas el cliente completa el pago en la terminal.
          contenido = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.point_of_sale_rounded,
                size: 48,
                color: OquaColors.aqua,
              ),
              const SizedBox(height: 12),
              const Text(
                'Pedile al cliente que complete el pago en la terminal.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .doc(rutaConfirmada!)
                    .snapshots(),
                builder: (context, snap) {
                  final String estado =
                      (snap.data?.data()
                          as Map<String, dynamic>?)?['estadoPagoMP']
                          ?.toString() ??
                      '';
                  if (estado == 'Aprobado') {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (Navigator.canPop(ctx)) Navigator.pop(ctx);
                    });
                    return const Text(
                      '✅ ¡Pago confirmado!',
                      style: TextStyle(
                        color: OquaColors.success,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  }
                  return const Text(
                    'Esperando confirmación…',
                    style: TextStyle(color: OquaColors.textSecondary, fontSize: 12),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () async {
                  await cloud_functions.FirebaseFunctions.instance
                      .httpsCallable('cancelarCobroPosnetMP')
                      .call({'cobroId': cobroId});
                  if (Navigator.canPop(ctx)) Navigator.pop(ctx);
                },
                child: const Text('Cancelar cobro'),
              ),
            ],
          );
        }

        return OquaDialog(
          title: const Row(
            children: [
              Icon(Icons.point_of_sale_rounded, color: OquaColors.aqua),
              SizedBox(width: 10),
              Text('Cobro con Posnet'),
            ],
          ),
          content: SizedBox(width: 340, child: contenido),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    ),
  );
}
