import 'package:cloud_firestore/cloud_firestore.dart';
import 'asignacion_deportiva_model.dart';

/// Compara sólo el día calendario (año/mes/día), no el instante exacto.
///
/// 🚨 Antes varias pantallas hacían `vencimiento.isAfter(DateTime.now())`
/// directo: si el Apto Médico vence el 16/11, eso da `false` ya desde la
/// medianoche del propio 16/11 (00:00 del 16 no es "después" de las 14:30
/// del 16) — el socio quedaba bloqueado en control de acceso un día ANTES
/// de que el vencimiento realmente ocurriera. Ahora la vigencia se evalúa
/// por día completo: sigue vigente durante todo el día de vencimiento y
/// recién se considera vencido al día siguiente.
bool vencimientoVigente(DateTime? vencimiento, [DateTime? ahora]) {
  if (vencimiento == null) return false;
  final hoy = ahora ?? DateTime.now();
  final vencDia = DateTime(vencimiento.year, vencimiento.month, vencimiento.day);
  final hoyDia = DateTime(hoy.year, hoy.month, hoy.day);
  return !vencDia.isBefore(hoyDia);
}

/// 🔒 QR Dinámico anti-capturas: valida que el token escaneado del carnet
/// coincida con el vigente en Firestore y que todavía no haya vencido. Se
/// extrae como función pura (en vez de quedar inline en
/// control_acceso_page.dart) para poder testearla sin un widget completo.
bool qrTokenValido(
  Map<String, dynamic> socioData,
  String tokenEscaneado, [
  DateTime? ahora,
]) {
  final String? tokenVigente = socioData['qrTokenActual']?.toString();
  final dynamic expiraRaw = socioData['qrTokenExpira'];
  if (tokenVigente == null || tokenVigente != tokenEscaneado) return false;
  if (expiraRaw == null) return false;
  final DateTime expira = expiraRaw is Timestamp
      ? expiraRaw.toDate()
      : (expiraRaw is DateTime ? expiraRaw : DateTime.fromMillisecondsSinceEpoch(0));
  return expira.isAfter(ahora ?? DateTime.now());
}

/// 🏊 Semáforo sanitario del natatorio: para reservar/usar un andarivel el
/// socio necesita Apto Médico vigente (requisito sanitario específico de
/// pileta, no aplica a pádel/gimnasio).
/// 🚧 TEMPORAL: el chequeo de pediculosis/micosis queda deshabilitado a
/// pedido — por ahora sólo se valida el Apto Médico. Para reactivarlo,
/// volver a sumar `&& vencimientoVigente(socio.vencimientoPediculosisMicosis)`.
bool semaforoSanitarioNatatorioOk(SocioModel socio) {
  return vencimientoVigente(socio.vencimientoAptoMedico);
}

/// Resultado de "espejar" una lista de asignaciones deportivas hacia los
/// campos planos legacy (`deporte`/`frecuencia`/`dias`/`idBloqueHorario`) que
/// siguen leyendo varias pantallas directo del mapa crudo de Firestore
/// (`control_acceso_page.dart`, `socio_detalle_page.dart`, `socios_page.dart`).
/// Se toma la primera asignación activa (o la primera de todas si ninguna
/// está activa) como "deporte principal" a efectos de esos lectores legacy.
class MirrorDeportivo {
  final String deporte;
  final String frecuencia;
  final List<String> dias;
  final String idBloqueHorario;

  const MirrorDeportivo({
    required this.deporte,
    required this.frecuencia,
    required this.dias,
    required this.idBloqueHorario,
  });
}

MirrorDeportivo mirrorDeportivoDesdeAsignaciones(
  List<AsignacionDeportivaModel> asignaciones,
) {
  if (asignaciones.isEmpty) {
    return const MirrorDeportivo(
      deporte: '',
      frecuencia: '',
      dias: [],
      idBloqueHorario: '',
    );
  }
  final elegida = asignaciones.firstWhere(
    (a) => a.activo,
    orElse: () => asignaciones.first,
  );
  return MirrorDeportivo(
    deporte: elegida.deporte,
    frecuencia: elegida.frecuencia,
    dias: elegida.horarios.map((h) => h.dia).toSet().toList(),
    idBloqueHorario: elegida.horarios.isNotEmpty
        ? elegida.horarios.first.idBloqueHorario
        : '',
  );
}

/// Reconstruye la lista de asignaciones deportivas para un socio "legacy"
/// (dado de alta antes de este cambio) a partir de sus campos planos. El id
/// se fija en `'legacy'` (no aleatorio) para que la clave de deduplicación de
/// facturación (`socioId_asignacionId`) y el doc de créditos de acceso
/// (`periodo_deporteSlug`) sean estables entre corridas, sin requerir ningún
/// script de migración.
List<AsignacionDeportivaModel> sintetizarAsignacionesLegacy({
  required String deporte,
  required String frecuencia,
  required List<String> dias,
  required String idBloqueHorario,
}) {
  if (deporte.isEmpty) return [];
  return [
    AsignacionDeportivaModel(
      id: 'legacy',
      deporte: deporte,
      frecuencia: frecuencia,
      horarios: dias
          .map((d) => HorarioAsignacion(dia: d, idBloqueHorario: idBloqueHorario))
          .toList(),
      activo: true,
    ),
  ];
}

class SocioModel {
  final String id;
  final String numeroSocio;
  final String nombre;
  final String dni;
  final String telefono;
  final String fotoUrl;
  final String aptoUrl;
  final DateTime fechaAlta;
  final bool activo;

  final DateTime? fechaNacimiento;
  final DateTime? vencimientoAptoMedico;
  final DateTime? vencimientoPediculosisMicosis;
  final String contactoEmergencia;
  final String contactoEmergencia2;

  // 🩺 OBRA SOCIAL (opcional)
  final String obraSocialNombre;
  final String obraSocialNumero;
  final String obraSocialPlan;

  // 📋 Ficha administrativa (opcional) — mismo mecanismo que aptoUrl, pero
  // para un documento distinto (no el apto médico).
  final String fichaAdministrativaUrl;

  // 🏅 MULTI-DEPORTE: un socio puede practicar varios deportes a la vez,
  // cada uno con su propia frecuencia, días/horarios, tarifa y créditos de
  // acceso. `deporte`/`frecuencia`/`dias`/`idBloqueHorario` abajo se
  // mantienen como espejo de la primera asignación activa (ver
  // [mirrorDeportivoDesdeAsignaciones]) para no romper pantallas que todavía
  // leen esos campos planos directo del documento de Firestore.
  final List<AsignacionDeportivaModel> asignacionesDeportivas;

  final String deporte;
  final String frecuencia;
  final List<String> dias;
  final String idBloqueHorario;

  /// Nombres (sin duplicados) de los deportes con asignación activa — campo
  /// `array-contains`-queryable para reemplazar `where('deporte', ...)`
  /// ahora que un socio puede tener más de uno.
  List<String> get deportesActivos => asignacionesDeportivas
      .where((a) => a.activo)
      .map((a) => a.deporte)
      .toSet()
      .toList();
  final double saldoCuentaCorriente;

  // 🏷️ CONTROL DE MATRÍCULA Y LÍNEA TEMPORAL DE PAGOS
  final bool matriculaAlDia;
  final DateTime? fechaPagoMatricula;
  final String ultimoMesPago;
  final String? mesesCubiertosHasta;
  final String huellaHash;
  final List<String>
  huellasHashes; // 👈 HUELLAS MÚLTIPLES (SOCIO / PAPÁ / MAMÁ)

  // 🏫 CONVENIO / ARANCEL ESCOLAR
  final bool esEstudianteEscuela;
  final String? colegioInstitucion;
  final String? gradoAnio;
  final double descuentoEscolarPorcentaje;

  // 👨‍👩‍👧‍👦 GRUPO FAMILIAR (descuento por vínculo con otros socios)
  final String? grupoFamiliarId;

  // 🎉 PROMOCIÓN DE INGRESO (ej. "25% + matrícula bonificada" para socios
  // nuevos) — asignada una vez al dar de alta desde el catálogo en
  // 'promociones_ingreso' (ver promocion_ingreso_model.dart). Compite con
  // el descuento escolar/familiar por el criterio de "el mayor de los
  // tres" (ver FamiliaService.calcularDescuentoCuota), nunca se acumulan.
  final double descuentoIngresoPorcentaje;
  final String? descuentoIngresoHasta; // "YYYY-MM" inclusive, o null = sin vencimiento
  final String? promoIngresoNombre;

  /// true si la promo de ingreso sigue vigente para facturar [periodo]
  /// ("YYYY-MM"). Sin vencimiento (duración indefinida) siempre que el
  /// porcentaje sea mayor a 0.
  bool promoIngresoVigenteEn(String periodo) {
    if (descuentoIngresoPorcentaje <= 0) return false;
    if (descuentoIngresoHasta == null) return true;
    return descuentoIngresoHasta!.compareTo(periodo) >= 0;
  }

  SocioModel({
    required this.id,
    required this.numeroSocio,
    required this.nombre,
    required this.dni,
    required this.telefono,
    required this.fotoUrl,
    required this.aptoUrl,
    required this.fechaAlta,
    required this.activo,
    this.fechaNacimiento,
    this.vencimientoAptoMedico,
    this.vencimientoPediculosisMicosis,
    required this.contactoEmergencia,
    this.contactoEmergencia2 = '',
    this.obraSocialNombre = '',
    this.obraSocialNumero = '',
    this.obraSocialPlan = '',
    this.fichaAdministrativaUrl = '',
    this.asignacionesDeportivas = const [],
    required this.deporte,
    required this.frecuencia,
    required this.dias,
    required this.idBloqueHorario,
    required this.saldoCuentaCorriente,
    this.matriculaAlDia = false,
    this.fechaPagoMatricula,
    this.ultimoMesPago = 'Sin Registros',
    this.mesesCubiertosHasta,
    this.huellaHash = '',
    this.huellasHashes = const [],
    this.esEstudianteEscuela = false,
    this.colegioInstitucion,
    this.gradoAnio,
    this.descuentoEscolarPorcentaje = 0.0,
    this.grupoFamiliarId,
    this.descuentoIngresoPorcentaje = 0.0,
    this.descuentoIngresoHasta,
    this.promoIngresoNombre,
  });

  factory SocioModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>? ?? {};

    DateTime? parseFecha(dynamic valor) {
      if (valor == null) return null;
      if (valor is Timestamp) return valor.toDate();
      if (valor is String) return DateTime.tryParse(valor);
      return null;
    }

    final List<dynamic> asignacionesRaw =
        data['asignacionesDeportivas'] as List<dynamic>? ?? [];
    List<AsignacionDeportivaModel> asignaciones = asignacionesRaw
        .map(
          (a) => AsignacionDeportivaModel.fromMap(Map<String, dynamic>.from(a)),
        )
        .toList();

    if (asignaciones.isEmpty) {
      asignaciones = sintetizarAsignacionesLegacy(
        deporte: data['deporte']?.toString() ?? '',
        frecuencia: data['frecuencia']?.toString() ?? '',
        dias: List<String>.from(data['dias'] ?? []),
        idBloqueHorario: data['idBloqueHorario']?.toString() ?? '',
      );
    }

    final MirrorDeportivo mirror = mirrorDeportivoDesdeAsignaciones(
      asignaciones,
    );

    return SocioModel(
      id: doc.id,
      numeroSocio: data['numeroSocio']?.toString() ?? doc.id,
      nombre: data['nombre']?.toString() ?? '',
      dni: data['dni']?.toString() ?? '',
      telefono: data['telefono']?.toString() ?? '',
      fotoUrl: data['fotoUrl']?.toString() ?? '',
      aptoUrl: data['aptoUrl']?.toString() ?? '',
      fechaAlta: parseFecha(data['fechaAlta']) ?? DateTime.now(),
      activo: data['activo'] == true,
      fechaNacimiento: parseFecha(data['fechaNacimiento']),
      vencimientoAptoMedico: parseFecha(data['vencimientoAptoMedico']),
      vencimientoPediculosisMicosis: parseFecha(
        data['vencimientoPediculosisMicosis'],
      ),
      contactoEmergencia: data['contactoEmergencia']?.toString() ?? '',
      contactoEmergencia2: data['contactoEmergencia2']?.toString() ?? '',
      obraSocialNombre: data['obraSocialNombre']?.toString() ?? '',
      obraSocialNumero: data['obraSocialNumero']?.toString() ?? '',
      obraSocialPlan: data['obraSocialPlan']?.toString() ?? '',
      fichaAdministrativaUrl:
          data['fichaAdministrativaUrl']?.toString() ?? '',
      asignacionesDeportivas: asignaciones,
      deporte: mirror.deporte.isEmpty
          ? (data['deporte']?.toString() ?? 'Socio Natatorio')
          : mirror.deporte,
      frecuencia: mirror.frecuencia,
      dias: mirror.dias,
      idBloqueHorario: mirror.idBloqueHorario,
      saldoCuentaCorriente:
          (data['saldoCuentaCorriente'] as num?)?.toDouble() ?? 0.0,
      matriculaAlDia: data['matriculaAlDia'] == true,
      fechaPagoMatricula: parseFecha(data['fechaPagoMatricula']),
      ultimoMesPago: data['ultimoMesPago']?.toString() ?? 'Sin Registros',
      mesesCubiertosHasta: data['mesesCubiertosHasta']?.toString(),
      huellaHash: data['huellaHash']?.toString() ?? '',
      huellasHashes: List<String>.from(data['huellasHashes'] ?? []),
      esEstudianteEscuela: data['esEstudianteEscuela'] == true,
      colegioInstitucion: data['colegioInstitucion']?.toString(),
      gradoAnio: data['gradoAnio']?.toString(),
      descuentoEscolarPorcentaje:
          (data['descuentoEscolarPorcentaje'] as num?)?.toDouble() ?? 0.0,
      grupoFamiliarId: data['grupoFamiliarId']?.toString(),
      descuentoIngresoPorcentaje:
          (data['descuentoIngresoPorcentaje'] as num?)?.toDouble() ?? 0.0,
      descuentoIngresoHasta: data['descuentoIngresoHasta']?.toString(),
      promoIngresoNombre: data['promoIngresoNombre']?.toString(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'numeroSocio': numeroSocio,
      'nombre': nombre,
      'dni': dni,
      'telefono': telefono,
      'fotoUrl': fotoUrl,
      'aptoUrl': aptoUrl,
      'fechaAlta': Timestamp.fromDate(fechaAlta),
      'activo': activo,
      'fechaNacimiento': fechaNacimiento != null
          ? Timestamp.fromDate(fechaNacimiento!)
          : null,
      'vencimientoAptoMedico': vencimientoAptoMedico != null
          ? Timestamp.fromDate(vencimientoAptoMedico!)
          : null,
      'vencimientoPediculosisMicosis': vencimientoPediculosisMicosis != null
          ? Timestamp.fromDate(vencimientoPediculosisMicosis!)
          : null,
      'contactoEmergencia': contactoEmergencia,
      'contactoEmergencia2': contactoEmergencia2,
      'obraSocialNombre': obraSocialNombre,
      'obraSocialNumero': obraSocialNumero,
      'obraSocialPlan': obraSocialPlan,
      'fichaAdministrativaUrl': fichaAdministrativaUrl,
      'asignacionesDeportivas': asignacionesDeportivas
          .map((a) => a.toMap())
          .toList(),
      'deportesActivos': deportesActivos,
      'deporte': deporte,
      'frecuencia': frecuencia,
      'dias': dias,
      'idBloqueHorario': idBloqueHorario,
      'saldoCuentaCorriente': saldoCuentaCorriente,
      'matriculaAlDia': matriculaAlDia,
      'fechaPagoMatricula': fechaPagoMatricula != null
          ? Timestamp.fromDate(fechaPagoMatricula!)
          : null,
      'ultimoMesPago': ultimoMesPago,
      'mesesCubiertosHasta': mesesCubiertosHasta,
      'huellaHash': huellaHash,
      'huellasHashes': huellasHashes,
      'esEstudianteEscuela': esEstudianteEscuela,
      'colegioInstitucion': colegioInstitucion,
      'gradoAnio': gradoAnio,
      'descuentoEscolarPorcentaje': descuentoEscolarPorcentaje,
      'grupoFamiliarId': grupoFamiliarId,
      'descuentoIngresoPorcentaje': descuentoIngresoPorcentaje,
      'descuentoIngresoHasta': descuentoIngresoHasta,
      'promoIngresoNombre': promoIngresoNombre,
    };
  }
}
