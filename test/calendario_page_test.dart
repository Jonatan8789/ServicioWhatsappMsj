import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:natatorio_app/features/calendario/calendario_page.dart';

// 🧪 Primer widget test del proyecto: antes sólo se testeaban
// repositorios/servicios (ver test/clase_padel_repository_test.dart). Acá se
// monta la pantalla REAL contra un FakeFirebaseFirestore en memoria — sin
// login ni Firebase real — para probar de punta a punta el flujo que pidió
// Edu: ver el profesor del día (pádel + cronograma), cargar una suplencia
// puntual y que se refleje sin perder el titular, cancelar una clase, y
// cargar un evento especial.
void main() {
  late FakeFirebaseFirestore firestore;
  late DateTime hoy;

  setUp(() async {
    firestore = FakeFirebaseFirestore();
    final ahora = DateTime.now();
    hoy = DateTime(ahora.year, ahora.month, ahora.day);

    await firestore.collection('profesores').doc('profeA').set({
      'nombre': 'Profesor Pádel A',
      'dni': '1',
      'telefono': '',
      'especialidades': ['Pádel'],
      'activo': true,
    });
    await firestore.collection('profesores').doc('profeB').set({
      'nombre': 'Profesor Suplente B',
      'dni': '2',
      'telefono': '',
      'especialidades': ['Natación'],
      'activo': true,
    });

    await firestore.collection('clases_padel').doc('clasePadel1').set({
      'nombre': 'Clase Intermedio',
      'profesorId': 'profeA',
      'profesorNombre': 'Profesor Pádel A',
      'cancha': 'Cancha 1',
      'fecha': Timestamp.fromDate(hoy),
      'horaInicio': 18,
      'duracionHoras': 1,
      'cupoMaximo': 4,
      'precioPorAlumno': 0.0,
      'reservaId': 'r1',
      'inscriptosIds': [],
      'inscriptosNombres': [],
      'listaEsperaIds': [],
      'listaEsperaNombres': [],
      'estadoClase': 'Programada',
      'creadoPor': 'admin1',
    });

    await firestore.collection('clases_cronograma').doc('claseCrono1').set({
      'cronogramaId': 'crono1',
      'idProfesor': 'profeB',
      'nombreProfesor': 'Profesor Suplente B',
      'deporte': 'Natación',
      'idBloqueHorario': '09:00 a 10:00 hs',
      'fecha': Timestamp.fromDate(hoy),
      'estadoClase': 'Programada',
      'profesorSuplenteId': null,
      'profesorSuplenteNombre': null,
      'motivoSuplencia': null,
    });

    await firestore.collection('eventos_calendario').doc('evento1').set({
      'titulo': 'Reunión de staff existente',
      'descripcion': '',
      'fecha': Timestamp.fromDate(hoy),
      'horaInicio': null,
      'horaFin': null,
      'profesorId': null,
      'profesorNombre': null,
      'creadoPor': 'admin1',
    });
  });

  Future<void> pumpCalendario(WidgetTester tester) async {
    // 👀 Superficie grande (equivale a un monitor de escritorio): evita que
    // el contenido de los diálogos (sin scroll propio) se recorte en la
    // ventana diminuta por defecto de flutter_test (800x600), que generaba
    // overflows espurios ajenos a lo que se quiere probar acá.
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: CalendarioPage(
          firestoreOverride: firestore,
          uidActualOverride: 'tester',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('muestra el profesor del día para pádel y cronograma', (
    tester,
  ) async {
    await pumpCalendario(tester);

    expect(find.textContaining('Clase Intermedio'), findsOneWidget);
    expect(find.textContaining('Profesor: Profesor Pádel A'), findsOneWidget);
    expect(find.textContaining('Profesor: Profesor Suplente B'), findsOneWidget);
    expect(find.textContaining('Reunión de staff existente'), findsOneWidget);
  });

  testWidgets(
    'cargar un suplente preserva el titular y lo refleja en la agenda',
    (tester) async {
      await pumpCalendario(tester);

      await tester.tap(find.byTooltip('Gestionar esta clase').first);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesor Suplente B').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      // Titular preservado en el doc, suplente cargado para hoy.
      final doc = await firestore
          .collection('clases_padel')
          .doc('clasePadel1')
          .get();
      expect(doc.data()!['profesorId'], 'profeA');
      expect(doc.data()!['profesorSuplenteId'], 'profeB');

      expect(
        find.textContaining(
          'Suplente: Profesor Suplente B (titular: Profesor Pádel A)',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('cancelar una clase puntual la marca sin tocar el turno', (
    tester,
  ) async {
    await pumpCalendario(tester);

    await tester.tap(find.byTooltip('Gestionar esta clase').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancelar esta clase'));
    await tester.pumpAndSettle();

    final doc = await firestore
        .collection('clases_padel')
        .doc('clasePadel1')
        .get();
    expect(doc.data()!['estadoClase'], 'Cancelada');
    expect(find.textContaining('Cancelada —'), findsOneWidget);
  });

  testWidgets('crear un evento especial lo persiste y lo muestra en el día', (
    tester,
  ) async {
    await pumpCalendario(tester);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Evento/Reunión'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Título (ej. Reunión de staff)'),
      'Capacitación de guardavidas',
    );
    await tester.tap(find.text('Guardar evento'));
    await tester.pumpAndSettle();

    final eventosSnap = await firestore.collection('eventos_calendario').get();
    expect(
      eventosSnap.docs.any(
        (d) => d.data()['titulo'] == 'Capacitación de guardavidas',
      ),
      isTrue,
    );
    expect(
      find.textContaining('Capacitación de guardavidas'),
      findsOneWidget,
    );
  });
}
