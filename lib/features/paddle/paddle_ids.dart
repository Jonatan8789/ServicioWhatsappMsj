/// Construye el id de documento de una reserva de cancha y los ids de sus
/// slots horarios ocupados.
///
/// Antes esta misma fórmula se repetía a mano en canchas_page.dart,
/// reserva_cancha_screen.dart y reserva_cancha_repository.dart (slots) — y
/// por separado, en el lado de Cloud Functions, en `_idsOcurrenciaCancha`
/// (functions/index.js). El formato tiene que coincidir byte a byte entre
/// Dart y JS para que una reserva creada por el motor de turnos fijos (JS)
/// sea reconocida como "ocupada" por la grilla y por reservarCanchaAtomica
/// (Dart) — si alguna vez se cambia acá, hay que cambiar también
/// `_idsOcurrenciaCancha`/`_fechaIdStrCancha` en functions/index.js.
///
/// 🕐 Media hora (1, 1.5 o 2 horas): `horaInicio`/`duracionHoras` ahora
/// aceptan valores con ".5" (ej. 18.5 = 18:30). Para no romper ninguna
/// reserva vieja ni ningún turno fijo ya generado, el formato de los ids
/// de slot sigue siendo EXACTAMENTE el de antes ("18hs") para cada hora
/// que una reserva cubre entera — sólo cuando una reserva empieza o
/// termina a la media hora aparece un sufijo nuevo ("18hs_A" = 18:00-18:30,
/// "18hs_B" = 18:30-19:00). Por eso el chequeo de solapamiento
/// (idsColisionPorMediaHora) revisa, para cada media hora, TANTO el id
/// clásico de hora completa COMO el de la mitad específica: una reserva
/// vieja (o cualquier reserva de hora completa, nueva o vieja) sigue
/// bloqueando sus dos mitades igual que siempre, sin necesidad de migrar
/// ningún dato ya existente.
library;

String fechaIdStrCancha(DateTime fecha) {
  return '${fecha.year}-${fecha.month}-${fecha.day}';
}

String canchaSinEspacios(String cancha) => cancha.replaceAll(' ', '');

/// Formatea una hora/duración para los ids: igual que antes para valores
/// enteros ("18", no "18.0" — Dart siempre le agrega ".0" a un double
/// entero), y "18.5" para una media hora.
String horaLabelPadel(double h) {
  final esEntera = h == h.roundToDouble();
  return esEntera ? h.toInt().toString() : h.toString();
}

/// Formatea una hora para mostrar en pantalla: "18:00" o "18:30".
String formatHoraPadel(double hora) {
  final horas = hora.floor();
  final minutos = ((hora - horas) * 60).round();
  return '${horas.toString().padLeft(2, '0')}:${minutos.toString().padLeft(2, '0')}';
}

String idReservaCancha({
  required DateTime fecha,
  required String cancha,
  required double horaInicio,
  required double duracionHoras,
}) {
  final fechaIdStr = fechaIdStrCancha(fecha);
  final canchaLimpia = canchaSinEspacios(cancha);
  return '${fechaIdStr}_${canchaLimpia}_${horaLabelPadel(horaInicio)}hs_duracion${horaLabelPadel(duracionHoras)}h';
}

/// Lista de (hora entera, mitad "A"=:00-:30 / "B"=:30-:00) que cubre una
/// reserva, descompuesta a la unidad más chica (media hora).
List<({int hora, String mitad})> _unidadesMediaHoraCancha({
  required double horaInicio,
  required double duracionHoras,
}) {
  final unidades = <({int hora, String mitad})>[];
  double h = horaInicio;
  final double fin = horaInicio + duracionHoras;
  while (h < fin - 0.001) {
    final horaEntera = h.floor();
    final esPrimeraMitad = (h - horaEntera) < 0.25;
    unidades.add((hora: horaEntera, mitad: esPrimeraMitad ? 'A' : 'B'));
    h += 0.5;
  }
  return unidades;
}

/// Ids de los documentos "slot" a ESCRIBIR para bloquear el horario de una
/// reserva. Usa el id clásico de hora completa ("18hs") para cada hora que
/// la reserva cubre entera (idéntico a como se generaba antes de que
/// existiera la media hora), y el sufijo "_A"/"_B" sólo para una media
/// hora suelta en una punta. La cancelación de una reserva tiene que volver
/// a llamar a esta misma función con su mismo horaInicio/duracionHoras para
/// borrar exactamente lo que se escribió acá.
List<String> idsSlotsCancha({
  required DateTime fecha,
  required String cancha,
  required double horaInicio,
  required double duracionHoras,
}) {
  final fechaIdStr = fechaIdStrCancha(fecha);
  final canchaLimpia = canchaSinEspacios(cancha);
  final ids = <String>[];
  double h = horaInicio;
  final double fin = horaInicio + duracionHoras;
  while (h < fin - 0.001) {
    final horaEntera = h.floor();
    final esPrimeraMitad = (h - horaEntera) < 0.25;
    final cubreHoraCompleta = esPrimeraMitad && (h + 1.0 <= fin + 0.001);
    if (cubreHoraCompleta) {
      ids.add('${fechaIdStr}_${canchaLimpia}_${horaEntera}hs');
      h += 1.0;
    } else {
      final mitad = esPrimeraMitad ? 'A' : 'B';
      ids.add('${fechaIdStr}_${canchaLimpia}_${horaEntera}hs_$mitad');
      h += 0.5;
    }
  }
  return ids;
}

/// Para cada media hora que ocupa una reserva, la lista de ids que, si
/// CUALQUIERA de ellos ya existe como documento, significa que esa media
/// hora está tomada: hay que revisar tanto el id clásico de hora completa
/// (una reserva —vieja o nueva— que tomó la hora entera) como el id de la
/// media hora específica.
List<List<String>> idsColisionPorMediaHoraCancha({
  required DateTime fecha,
  required String cancha,
  required double horaInicio,
  required double duracionHoras,
}) {
  final fechaIdStr = fechaIdStrCancha(fecha);
  final canchaLimpia = canchaSinEspacios(cancha);
  final unidades = _unidadesMediaHoraCancha(
    horaInicio: horaInicio,
    duracionHoras: duracionHoras,
  );
  return [
    for (final u in unidades)
      [
        '${fechaIdStr}_${canchaLimpia}_${u.hora}hs',
        '${fechaIdStr}_${canchaLimpia}_${u.hora}hs_${u.mitad}',
      ],
  ];
}
