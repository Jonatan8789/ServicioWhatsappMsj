import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:natatorio_app/features/socios/socio_model.dart';
import 'package:natatorio_app/features/tarifas/tarifa_model.dart';
import 'package:natatorio_app/services/familia_service.dart';

class LiquidacionCuotasService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FamiliaService _familiaService = FamiliaService();

  Future<Map<String, dynamic>> generarCuotasPeriodo({
    required String periodo, // "YYYY-MM"
    required String nombreMes, // "Agosto 2026"
  }) async {
    int procesados = 0;
    int omitidosYaExistentes = 0;
    int omitidosPorPromocion = 0; // 👈 NUEVO: Contador de promos vigentes
    int fallidosSinTarifa = 0;
    double totalDebitado = 0.0;

    try {
      final tarifasSnap = await _firestore.collection('tarifas').get();
      final List<TarifaModel> listaTarifas = [];
      for (var doc in tarifasSnap.docs) {
        listaTarifas.add(TarifaModel.fromFirestore(doc.id, doc.data()));
      }

      final DateTime hoy = DateTime.now();

      final sociosSnap = await _firestore
          .collection('socios')
          .where('activo', isEqualTo: true)
          .get();

      // 🚀 OPTIMIZACIÓN: antes esto hacía 2-3 lecturas de Firestore POR
      // SOCIO dentro del loop (verificación de cuota paga, verificación de
      // movimiento ya generado, conteo de grupo familiar) — con 500+ socios
      // activos eso son 1000-1500+ round-trips seriales antes de escribir
      // nada. Ahora se resuelve todo con 2 consultas `collectionGroup` (una
      // sola vez, fuera del loop) más un cálculo en memoria para el tamaño
      // de cada grupo familiar a partir de los socios activos ya cargados.
      // 🏷️ Multi-deporte: la deduplicación ya no puede ser "por socio" (hoy
      // un socio puede tener varias cuotas en el mismo período, una por cada
      // asignación deportiva activa) — se llavea por 'socioId_asignacionId'
      // para que facturar un deporte nuevo a mitad de ciclo, o un pago
      // manual de UN deporte puntual, no bloquee/duplique la facturación del
      // resto de las asignaciones del mismo socio.
      //
      // El cobro manual en caja (pos_caja_page.dart, 'esCuotaSocial') sigue
      // generando un único doc de 'cuotas_pagas' SIN 'asignacionId' (cobra
      // "la cuota" del socio, no todavía por deporte individual) — esos
      // casos se tratan como un pago genérico que cubre TODAS las
      // asignaciones activas del socio ese período, igual que el
      // comportamiento de antes de este cambio.
      final Set<String> sociosConPagoGenerico = {};
      final Set<String> clavesConPagoEspecifico = {};

      void registrarPago(QueryDocumentSnapshot<Map<String, dynamic>> d) {
        final socioId = d.reference.parent.parent!.id;
        final asignacionId = d.data()['asignacionId']?.toString();
        if (asignacionId == null || asignacionId.isEmpty) {
          sociosConPagoGenerico.add(socioId);
        } else {
          clavesConPagoEspecifico.add('${socioId}_$asignacionId');
        }
      }

      final cuotasPagasSnap = await _firestore
          .collectionGroup('cuotas_pagas')
          .where('periodo', isEqualTo: periodo)
          .get();
      for (var d in cuotasPagasSnap.docs) {
        registrarPago(d);
      }

      final movimientosPeriodoSnap = await _firestore
          .collectionGroup('cuenta_corriente')
          .where('periodo', isEqualTo: periodo)
          .get();
      for (var d in movimientosPeriodoSnap.docs) {
        registrarPago(d);
      }

      final Map<String, int> tamanoGrupoFamiliar = {};
      for (var doc in sociosSnap.docs) {
        final String? grupo = doc.data()['grupoFamiliarId']?.toString();
        if (grupo != null && grupo.isNotEmpty) {
          tamanoGrupoFamiliar[grupo] = (tamanoGrupoFamiliar[grupo] ?? 0) + 1;
        }
      }

      WriteBatch batch = _firestore.batch();
      int contadorBatch = 0;

      for (var docSocio in sociosSnap.docs) {
        final socio = SocioModel.fromFirestore(docSocio);

        // 🌟 1. VERIFICACIÓN DE EXENCIÓN POR PROMOCIÓN MULTIMES VIGENTE
        if (socio.mesesCubiertosHasta != null &&
            socio.mesesCubiertosHasta!.compareTo(periodo) >= 0) {
          omitidosPorPromocion++;
          continue; // No le genera cuota este mes porque tiene la promo paga
        }

        // 📌 Pago genérico (cobro manual en caja, sin asignacionId): cubre
        // TODAS las asignaciones activas de este socio para el período.
        if (sociosConPagoGenerico.contains(socio.id)) {
          omitidosYaExistentes++;
          continue;
        }

        // 4. Cálculo del descuento — escolar vs. familiar NO se acumulan (se
        // aplica el mayor de los dos) para evitar descuentos compuestos
        // fuera de control. Se calcula una sola vez por socio y se aplica a
        // la cuota de CADA deporte activo (multi-deporte: una línea de
        // cuenta corriente por asignación, no una sola por socio). Misma
        // regla que el cobro manual en caja — ver FamiliaService.
        final int integrantesGrupo =
            (socio.grupoFamiliarId != null && socio.grupoFamiliarId!.isNotEmpty)
                ? (tamanoGrupoFamiliar[socio.grupoFamiliarId!] ?? 0)
                : 0;
        final descuento = _familiaService.calcularDescuentoCuota(
          esEstudianteEscuela: socio.esEstudianteEscuela,
          descuentoEscolarPorcentaje: socio.descuentoEscolarPorcentaje,
          integrantesGrupoFamiliar: integrantesGrupo,
          descuentoIngresoPorcentaje: socio.promoIngresoVigenteEn(periodo)
              ? socio.descuentoIngresoPorcentaje
              : 0.0,
          motivoIngreso: socio.promoIngresoNombre,
        );
        final double descuentoPorcentaje = descuento.porcentaje;
        final String? motivoDescuento = descuento.motivo;

        for (var asignacion in socio.asignacionesDeportivas.where(
          (a) => a.activo,
        )) {
          // 📌 Dedup por 'socioId_asignacionId': una cuota manual o
          // automática de UN deporte no bloquea ni duplica la de los demás.
          final String clave = '${socio.id}_${asignacion.id}';
          if (clavesConPagoEspecifico.contains(clave)) {
            omitidosYaExistentes++;
            continue;
          }

          // 🔍 Buscar la tarifa mensual regular de ESTE deporte
          double? precioBase;
          for (var tarifa in listaTarifas) {
            if (tarifa.deporte == asignacion.deporte &&
                tarifa.frecuencia == asignacion.frecuencia &&
                tarifa.esVigenteEn(hoy)) {
              precioBase = tarifa.precioRegular;
              break;
            }
          }

          if (precioBase == null || precioBase <= 0) {
            fallidosSinTarifa++;
            continue;
          }

          final double descuentoMonto =
              precioBase * (descuentoPorcentaje / 100);
          final double montoFinal = precioBase - descuentoMonto;

          final DocumentReference docMovimientoRef = _firestore
              .collection('socios')
              .doc(socio.id)
              .collection('cuenta_corriente')
              .doc();

          String detalleConcepto =
              'Cuota Mensual $nombreMes - ${asignacion.deporte} (${asignacion.frecuencia})';
          if (descuentoPorcentaje > 0) {
            detalleConcepto +=
                ' [Dto. $motivoDescuento ${descuentoPorcentaje.toStringAsFixed(0)}%]';
          }

          batch.set(docMovimientoRef, {
            'fecha': DateTime.now(),
            'tipo': 'Cuota Mensual',
            'periodo': periodo,
            'mesPeriodo': periodo,
            'asignacionId': asignacion.id,
            'concepto': detalleConcepto,
            'precioBase': precioBase,
            'descuentoAplicado': descuentoMonto,
            'monto': montoFinal,
            'estado': 'Pendiente',
            'origen': 'LIQUIDACION_MASIVA',
            'facturadoArca': false,
          });

          final DocumentReference socioRef = _firestore
              .collection('socios')
              .doc(socio.id);
          batch.update(socioRef, {
            'saldoCuentaCorriente': FieldValue.increment(-montoFinal),
          });

          procesados++;
          totalDebitado += montoFinal;
          contadorBatch += 2;

          if (contadorBatch >= 450) {
            await batch.commit();
            batch = _firestore.batch();
            contadorBatch = 0;
          }
        }
      }

      if (contadorBatch > 0) {
        await batch.commit();
      }

      return {
        'exito': true,
        'procesados': procesados,
        'omitidos': omitidosYaExistentes,
        'omitidosPorPromocion': omitidosPorPromocion,
        'fallidosSinTarifa': fallidosSinTarifa,
        'totalDebitado': totalDebitado,
      };
    } catch (e) {
      return {'exito': false, 'error': e.toString()};
    }
  }
}
