import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../paddle/paddle_ids.dart';
import '../paddle/reserva_cancha_model.dart';
import '../paddle/reserva_cancha_repository.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class SocioReservaPaddlePage extends StatefulWidget {
  final String socioId;
  final String socioNombre;

  const SocioReservaPaddlePage({
    super.key,
    required this.socioId,
    required this.socioNombre,
  });

  @override
  State<SocioReservaPaddlePage> createState() => _SocioReservaPaddlePageState();
}

class _SocioReservaPaddlePageState extends State<SocioReservaPaddlePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  DateTime _fechaSeleccionada = DateTime.now();
  String? _canchaSeleccionada;
  int? _horaInicioSeleccionada;
  bool _alquilaPaleta = false;
  bool _alquilaPelotas = false;

  // Parámetros por defecto
  double _precioBase = 4500.0;
  int _horaApertura = 8;
  int _horaCierre = 23;

  // 🚨 Antes el stream se armaba de nuevo en cada build() (p.ej. al tocar un
  // horario o la paleta/pelotas), así que StreamBuilder cancelaba y
  // resuscribía el listener de Firestore aunque el día consultado no
  // cambiara. Ahora se cachea y sólo se reconstruye cuando cambia la fecha.
  late Stream<QuerySnapshot> _reservasDelDiaStream =
      _streamReservasDelDia(_fechaSeleccionada);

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

  Future<void> _confirmarReservaSocio() async {
    if (_canchaSeleccionada == null || _horaInicioSeleccionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor, selecciona una cancha y un horario.'),
        ),
      );
      return;
    }

    // 🚨 Antes este ID terminaba en "_socioApp", distinto del esquema que
    // usan canchas_page.dart / reserva_cancha_screen.dart
    // ("..._duracion{n}h"), así que una reserva hecha acá y otra hecha por
    // el staff para el mismo horario nunca colisionaban entre sí — dos
    // reservas "válidas" para la misma cancha/hora. Ahora se usa el mismo
    // esquema de ID (centralizado en paddle_ids.dart) y, además, se repite
    // la misma verificación de solapamiento que hacen esas pantallas antes
    // de guardar.
    final reservaId = idReservaCancha(
      fecha: _fechaSeleccionada,
      cancha: _canchaSeleccionada!,
      horaInicio: _horaInicioSeleccionada!.toDouble(),
      duracionHoras: 1,
    );

    try {
      final nuevaReserva = ReservaCanchaModel(
        id: reservaId,
        cancha: _canchaSeleccionada!,
        nombreCliente: widget.socioNombre,
        socioId: widget.socioId,
        fecha: _fechaSeleccionada,
        horaInicio: _horaInicioSeleccionada!.toDouble(),
        duracionHoras: 1,
        precio:
            _precioBase +
            (_alquilaPaleta ? 1500 : 0) +
            (_alquilaPelotas ? 1000 : 0),
        metodoPago: 'Cuenta Corriente',
      );

      // 🚨 Antes chequeaba solapamiento con un `get()` y recién después
      // escribía la reserva aparte (TOCTOU) — ver reserva_cancha_repository.dart.
      try {
        await reservarCanchaAtomica(
          firestore: _firestore,
          reserva: nuevaReserva,
          datosExtra: const {'origen': 'Portal Socio'},
        );
      } on HorarioOcupadoException {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Ese horario ya fue reservado. Elegí otro turno.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎾 Turno reservado correctamente'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al reservar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fechaIdStr = fechaIdStrCancha(_fechaSeleccionada);

    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(
        title: const Text('Reservar Cancha de Pádel'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // SELECCIÓN DE FECHA
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.calendar_month,
                  color: OquaColors.petrol,
                ),
                title: Text(
                  'Fecha: ${DateFormat('dd/MM/yyyy').format(_fechaSeleccionada)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _fechaSeleccionada,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 15)),
                  );
                  if (picked != null) {
                    setState(() {
                      _fechaSeleccionada = picked;
                      _reservasDelDiaStream = _streamReservasDelDia(picked);
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: 20),

            // DETALLE DE LA SELECCIÓN
            if (_canchaSeleccionada != null && _horaInicioSeleccionada != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: OquaColors.mint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: OquaColors.aqua.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _canchaSeleccionada!,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: OquaColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Horario: ${_horaInicioSeleccionada!.toString().padLeft(2, '0')}:00 hs',
                          style: const TextStyle(color: OquaColors.textSecondary),
                        ),
                      ],
                    ),
                    const Icon(
                      Icons.check_circle_rounded,
                      color: OquaColors.aqua,
                      size: 28,
                    ),
                  ],
                ),
              ),

            const Text(
              'Disponibilidad de Canchas',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: OquaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),

            // GRILLA DE HORARIOS DINÁMICA
            StreamBuilder<QuerySnapshot>(
              stream: _reservasDelDiaStream,
              builder: (context, snapshot) {
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());

                // Mapear reservas activas
                final reservasMap = <String, bool>{};
                for (var doc in snapshot.data!.docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final DateTime fechaRes = (data['fecha'] as Timestamp)
                      .toDate();
                  final String fId = fechaIdStrCancha(fechaRes);
                  if (fId == fechaIdStr) {
                    final String cancha = data['cancha'] ?? '';
                    final int hInicio = data['horaInicio'] ?? 0;
                    final int duracion = data['duracionHoras'] ?? 1;
                    for (int i = 0; i < duracion; i++) {
                      reservasMap["${cancha}_${hInicio + i}"] = true;
                    }
                  }
                }

                final canchas = [
                  'Cancha 1 Cristal',
                  'Cancha 2 Cristal',
                  'Cancha 3 Muro',
                ];

                return Column(
                  children: canchas.map((cancha) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: OquaColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: OquaColors.surfaceBorder),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        title: Text(
                          cancha,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: OquaColors.textPrimary,
                          ),
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: List.generate(
                                _horaCierre - _horaApertura,
                                (index) {
                                  final hora = _horaApertura + index;
                                  final bool ocupado =
                                      reservasMap["${cancha}_$hora"] ?? false;
                                  final bool seleccionado =
                                      _canchaSeleccionada == cancha &&
                                      _horaInicioSeleccionada == hora;

                                  return InkWell(
                                    onTap: ocupado
                                        ? null
                                        : () {
                                            setState(() {
                                              _canchaSeleccionada = cancha;
                                              _horaInicioSeleccionada = hora;
                                            });
                                          },
                                    child: Container(
                                      width: 100,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ocupado
                                            ? OquaColors.dangerSoft
                                            : (seleccionado
                                                  ? OquaColors.petrol
                                                  : OquaColors.successSoft),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: ocupado
                                              ? OquaColors.danger.withValues(alpha: 0.35)
                                              : (seleccionado
                                                    ? OquaColors.petrol
                                                    : OquaColors.success.withValues(alpha: 0.35)),
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            "${hora.toString().padLeft(2, '0')}:00 hs",
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: ocupado
                                                  ? OquaColors.danger
                                                  : (seleccionado
                                                        ? Colors.white
                                                        : OquaColors.success),
                                            ),
                                          ),
                                          Text(
                                            ocupado ? 'Ocupado' : 'Disponible',
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: ocupado
                                                  ? OquaColors.danger
                                                  : (seleccionado
                                                        ? Colors.white70
                                                        : OquaColors.success),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),

            const SizedBox(height: 12),
            CheckboxListTile(
              title: const Text('Alquiler de Paleta'),
              value: _alquilaPaleta,
              onChanged: (val) => setState(() => _alquilaPaleta = val ?? false),
            ),
            CheckboxListTile(
              title: const Text('Alquiler Tubo de Pelotas'),
              value: _alquilaPelotas,
              onChanged: (val) =>
                  setState(() => _alquilaPelotas = val ?? false),
            ),
            const SizedBox(height: 24),

            OquaButton(
              label: 'Confirmar Reserva',
              onPressed: _confirmarReservaSocio,
            ),
          ],
        ),
      ),
    );
  }
}
