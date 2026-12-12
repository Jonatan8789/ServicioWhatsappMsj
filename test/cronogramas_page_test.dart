import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:natatorio_app/features/profesores/cronogramas_page.dart';

// 🧪 Cubre el pedido de Edu: cargar un profesor que dicta la misma actividad
// varias horas seguidas (ej. 8 a 11) tildando varios bloques en una sola
// carga, administrar esos bloques como UN grupo (editar/eliminar juntos) y
// que editar un grupo in-place reconcilie los docs 'cronogramas' en vez de
// crear duplicados.
void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() async {
    firestore = FakeFirebaseFirestore();

    await firestore.collection('configuracion').doc('horarios').set({
      'bloques': [
        {'horaInicio': '08:00', 'horaFin': '09:00'},
        {'horaInicio': '09:00', 'horaFin': '10:00'},
        {'horaInicio': '10:00', 'horaFin': '11:00'},
      ],
    });

    await firestore.collection('profesores').doc('profeA').set({
      'nombre': 'Profesora Natación A',
      'dni': '1',
      'telefono': '',
      'especialidades': ['Natación'],
      'activo': true,
    });
    await firestore.collection('profesores').doc('profeB').set({
      'nombre': 'Profesor Natación B',
      'dni': '2',
      'telefono': '',
      'especialidades': ['Natación'],
      'activo': true,
    });
  });

  Future<void> pumpCronogramas(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: CronogramasPage(firestoreOverride: firestore)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> crearGrupoDePrueba(FakeFirebaseFirestore db) async {
    final batch = db.batch();
    for (final bloque in [
      '08:00 a 09:00 hs',
      '09:00 a 10:00 hs',
      '10:00 a 11:00 hs',
    ]) {
      final ref = db.collection('cronogramas').doc();
      batch.set(ref, {
        'idProfesor': 'profeA',
        'nombreProfesor': 'Profesora Natación A',
        'deporte': 'Natación',
        'dias': ['Lunes'],
        'idBloqueHorario': bloque,
      });
    }
    await batch.commit();
  }

  testWidgets(
    'tildar 3 bloques y guardar crea 3 docs con mismo profesor/deporte/días',
    (tester) async {
      await pumpCronogramas(tester);

      await tester.tap(find.byType(DropdownMenu<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesora Natación A').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('08:00 a 09:00 hs'));
      await tester.tap(find.text('09:00 a 10:00 hs'));
      await tester.tap(find.text('10:00 a 11:00 hs'));
      await tester.tap(find.text('Lunes'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Vincular Horario'));
      await tester.pumpAndSettle();

      final snap = await firestore.collection('cronogramas').get();
      expect(snap.docs.length, 3);
      for (final doc in snap.docs) {
        expect(doc.data()['idProfesor'], 'profeA');
        expect(doc.data()['deporte'], 'Natación');
        expect(doc.data()['dias'], ['Lunes']);
      }
    },
  );

  testWidgets('la grilla agrupa los 3 bloques en una sola tarjeta', (
    tester,
  ) async {
    await crearGrupoDePrueba(firestore);
    await pumpCronogramas(tester);

    expect(find.textContaining('Natación — Profesora Natación A'), findsOneWidget);
    expect(
      find.textContaining(
        'Bloques: 08:00 a 09:00 hs, 09:00 a 10:00 hs, 10:00 a 11:00 hs',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'editar el grupo cambiando el profesor y destildando un bloque actualiza 2 docs y borra 1',
    (tester) async {
      await crearGrupoDePrueba(firestore);
      await pumpCronogramas(tester);

      await tester.tap(find.byTooltip('Editar'));
      await tester.pumpAndSettle();

      // Destilda el bloque de 10 a 11.
      await tester.tap(find.text('10:00 a 11:00 hs'));
      await tester.pumpAndSettle();

      // Cambia el profesor del grupo.
      await tester.tap(find.byType(DropdownMenu<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesor Natación B').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      final snap = await firestore.collection('cronogramas').get();
      expect(snap.docs.length, 2);
      for (final doc in snap.docs) {
        expect(doc.data()['idProfesor'], 'profeB');
        expect(doc.data()['idBloqueHorario'], isNot('10:00 a 11:00 hs'));
      }
    },
  );

  testWidgets('eliminar el grupo borra los 3 docs', (tester) async {
    await crearGrupoDePrueba(firestore);
    await pumpCronogramas(tester);

    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();

    final snap = await firestore.collection('cronogramas').get();
    expect(snap.docs, isEmpty);
  });
}
