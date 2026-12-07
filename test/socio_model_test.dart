import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:natatorio_app/features/socios/asignacion_deportiva_model.dart';
import 'package:natatorio_app/features/socios/socio_model.dart';

void main() {
  group('sintetizarAsignacionesLegacy', () {
    test('un socio sin deporte no genera ninguna asignación', () {
      final asignaciones = sintetizarAsignacionesLegacy(
        deporte: '',
        frecuencia: '',
        dias: const [],
        idBloqueHorario: '',
      );

      expect(asignaciones, isEmpty);
    });

    test(
      'reconstruye una asignación estable (id "legacy") a partir de los campos planos',
      () {
        final asignaciones = sintetizarAsignacionesLegacy(
          deporte: 'Pádel',
          frecuencia: '2 veces por semana',
          dias: const ['Lunes', 'Miércoles'],
          idBloqueHorario: 'bloque-19-20',
        );

        expect(asignaciones, hasLength(1));
        final asignacion = asignaciones.first;
        expect(asignacion.id, 'legacy');
        expect(asignacion.deporte, 'Pádel');
        expect(asignacion.frecuencia, '2 veces por semana');
        expect(asignacion.activo, isTrue);
        expect(asignacion.horarios, hasLength(2));
        expect(asignacion.horarios[0].dia, 'Lunes');
        expect(asignacion.horarios[0].idBloqueHorario, 'bloque-19-20');
        expect(asignacion.horarios[1].dia, 'Miércoles');
      },
    );

    test(
      'sintetizar dos veces seguidas da siempre el mismo id — clave para que '
      'la deduplicación de facturación y los contadores de crédito de acceso '
      'no se rompan entre corridas',
      () {
        final primera = sintetizarAsignacionesLegacy(
          deporte: 'Natación',
          frecuencia: 'Pase Libre',
          dias: const [],
          idBloqueHorario: '',
        );
        final segunda = sintetizarAsignacionesLegacy(
          deporte: 'Natación',
          frecuencia: 'Pase Libre',
          dias: const [],
          idBloqueHorario: '',
        );

        expect(primera.first.id, segunda.first.id);
      },
    );
  });

  group('mirrorDeportivoDesdeAsignaciones', () {
    test('lista vacía da un mirror vacío', () {
      final mirror = mirrorDeportivoDesdeAsignaciones(const []);

      expect(mirror.deporte, isEmpty);
      expect(mirror.frecuencia, isEmpty);
      expect(mirror.dias, isEmpty);
      expect(mirror.idBloqueHorario, isEmpty);
    });

    test(
      'con varias asignaciones activas, toma la PRIMERA activa (no la primera de la lista)',
      () {
        final asignaciones = [
          AsignacionDeportivaModel(
            deporte: 'Gimnasio',
            frecuencia: '3 veces por semana',
            activo: false,
            horarios: const [
              HorarioAsignacion(dia: 'Martes', idBloqueHorario: 'b1'),
            ],
          ),
          AsignacionDeportivaModel(
            deporte: 'Pádel',
            frecuencia: '2 veces por semana',
            activo: true,
            horarios: const [
              HorarioAsignacion(dia: 'Lunes', idBloqueHorario: 'b2'),
              HorarioAsignacion(dia: 'Miércoles', idBloqueHorario: 'b2'),
            ],
          ),
        ];

        final mirror = mirrorDeportivoDesdeAsignaciones(asignaciones);

        expect(mirror.deporte, 'Pádel');
        expect(mirror.frecuencia, '2 veces por semana');
        expect(mirror.dias, containsAll(['Lunes', 'Miércoles']));
        expect(mirror.idBloqueHorario, 'b2');
      },
    );

    test(
      'si ninguna asignación está activa, usa la primera de la lista igual',
      () {
        final asignaciones = [
          AsignacionDeportivaModel(
            deporte: 'Gimnasio',
            frecuencia: '1 vez por semana',
            activo: false,
          ),
        ];

        final mirror = mirrorDeportivoDesdeAsignaciones(asignaciones);

        expect(mirror.deporte, 'Gimnasio');
      },
    );
  });

  group('SocioModel.fromFirestore / toFirestore — compatibilidad legacy', () {
    test(
      'un documento SIN asignacionesDeportivas (socio legacy) se sintetiza en 1 al leer y se espeja igual al re-guardar',
      () async {
        final firestore = FakeFirebaseFirestore();
        final docRef = await firestore.collection('socios').add({
          'numeroSocio': '123',
          'nombre': 'Juana Pérez',
          'dni': '30111222',
          'telefono': '1122334455',
          'fotoUrl': '',
          'aptoUrl': '',
          'activo': true,
          'contactoEmergencia': '',
          'deporte': 'Natación',
          'frecuencia': '2 veces por semana',
          'dias': ['Martes', 'Jueves'],
          'idBloqueHorario': 'bloque-a',
          'saldoCuentaCorriente': 0.0,
        });
        final snap = await docRef.get();

        final socio = SocioModel.fromFirestore(snap);

        expect(socio.asignacionesDeportivas, hasLength(1));
        expect(socio.asignacionesDeportivas.first.deporte, 'Natación');
        expect(socio.asignacionesDeportivas.first.id, 'legacy');
        expect(socio.deporte, 'Natación');
        expect(socio.frecuencia, '2 veces por semana');
        expect(socio.dias, containsAll(['Martes', 'Jueves']));

        final mapaGuardado = socio.toFirestore();
        expect(mapaGuardado['asignacionesDeportivas'], hasLength(1));
        expect(mapaGuardado['deportesActivos'], ['Natación']);
        expect(mapaGuardado['deporte'], 'Natación');
      },
    );

    test(
      'un documento CON asignacionesDeportivas (multi-deporte) no se vuelve a sintetizar desde los campos planos',
      () async {
        final firestore = FakeFirebaseFirestore();
        final docRef = await firestore.collection('socios').add({
          'numeroSocio': '456',
          'nombre': 'Carlos Gómez',
          'dni': '28333444',
          'telefono': '1133445566',
          'fotoUrl': '',
          'aptoUrl': '',
          'activo': true,
          'contactoEmergencia': '',
          'asignacionesDeportivas': [
            {
              'id': 'a1',
              'deporte': 'Pádel',
              'frecuencia': '2 veces por semana',
              'activo': true,
              'horarios': [
                {'dia': 'Lunes', 'idBloqueHorario': 'b1'},
              ],
            },
            {
              'id': 'a2',
              'deporte': 'Gimnasio',
              'frecuencia': '1 vez por semana',
              'activo': true,
              'horarios': [
                {'dia': 'Viernes', 'idBloqueHorario': 'b2'},
              ],
            },
          ],
          'saldoCuentaCorriente': 0.0,
        });
        final snap = await docRef.get();

        final socio = SocioModel.fromFirestore(snap);

        expect(socio.asignacionesDeportivas, hasLength(2));
        expect(socio.deportesActivos, containsAll(['Pádel', 'Gimnasio']));
        // Mirror toma la primera ACTIVA de la lista persistida (Pádel).
        expect(socio.deporte, 'Pádel');
      },
    );
  });
}
