import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';
import 'package:agenda_medica/features/estadisticas/consultas/providers/appointment_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/appointment_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/consultas/widgets/appointment_group_cards.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/fake_appointment_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/tabs/appointment_statistics_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/load_roboto.dart';
import 'appointment_statistics_fixtures.dart';

/// Responde con lo que diga [answer], sin mirar qué agrupación se pidió.
class _Repository implements AppointmentStatisticsRepository {
  _Repository(this.answer);

  AppointmentStatistics Function(AppointmentGrouping? grouping) answer;
  final calls = <AppointmentGrouping?>[];

  @override
  Future<AppointmentStatistics> statistics({
    DateTime? from,
    DateTime? to,
    AppointmentGrouping? grouping,
  }) async {
    calls.add(grouping);
    return answer(grouping);
  }
}

Widget _app(AppointmentStatisticsRepository repository, {double scale = 1}) =>
    ProviderScope(
      overrides: [
        appointmentStatisticsRepositoryProvider.overrideWith(
          (ref) async => repository,
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: AppointmentStatisticsTab()),
      ),
    );

Future<void> _pump(
  WidgetTester tester,
  AppointmentStatisticsRepository repository, {
  Size size = const Size(900, 3000),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(repository, scale: scale));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(ChoiceChip, label);
  await tester.ensureVisible(chip);
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

AppointmentStatistics _grouped(
  AppointmentGrouping grouping,
  List<AppointmentGroup> groups,
) => statisticsOf(groupedBy: grouping, groups: groups);

List<AppointmentGroup> _specialties(int count) => [
  for (var i = 1; i <= count; i++) groupOf(id: i, name: 'Especialidad $i'),
];

Finder _card(int index) => find.byKey(Key('stats-group-card-$index'));

Finder _cards() => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('stats-group-card-'),
);

Finder _textIn(Finder parent, String text) =>
    find.descendant(of: parent, matching: find.text(text));

String _shown(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('stats-groups-shown'))).data!;

void main() {
  setUpAll(loadRoboto);

  group('qué se muestra', () {
    testWidgets('sin agrupar no hay título ni tarjetas de grupo', (
      tester,
    ) async {
      await _pump(tester, _Repository((_) => statisticsOf()));

      expect(find.byKey(const Key('stats-groups-title')), findsNothing);
      expect(_cards(), findsNothing);
      expect(find.byKey(const Key('stats-groups-unavailable')), findsNothing);
      expect(find.byKey(const Key('stats-groups-empty')), findsNothing);
    });

    testWidgets('por especialidad: título, nombre, total y siete estados', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 3, name: 'Cardiología'),
          groupOf(
            id: 4,
            name: 'Dermatología',
            counts: [0, 1, 0, 0, 0, 0, 0],
            total: 1,
          ),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Especialidad');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-groups-title'))).data,
        'Consultas por especialidad',
      );
      expect(_cards(), findsNWidgets(2));
      expect(_textIn(_card(0), 'Cardiología'), findsOneWidget);
      expect(_textIn(_card(0), '50 consultas'), findsOneWidget);
      // En singular solo con exactamente 1.
      expect(_textIn(_card(1), '1 consulta'), findsOneWidget);
      // Los siete estados, en orden, con su cantidad.
      final counts = [10, 30, 4, 1, 3, 1, 1];
      for (var i = 0; i < 7; i++) {
        expect(_textIn(_card(0), statusLabels[i]), findsOneWidget);
        final row = find.byKey(Key('stats-group-0-state-$i'));
        expect(_textIn(row, statusLabels[i]), findsOneWidget);
        expect(_textIn(row, '${counts[i]}'), findsOneWidget);
      }
      // Las filas van una debajo de otra en el orden fijo.
      final tops = [
        for (var i = 0; i < 7; i++)
          tester.getTopLeft(find.byKey(Key('stats-group-0-state-$i'))).dy,
      ];
      expect([...tops]..sort(), tops);
    });

    testWidgets('el total de la tarjeta es el del servidor, no la suma', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 3, name: 'Cardiología', total: 77),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Especialidad');

      expect(_textIn(_card(0), '77 consultas'), findsOneWidget);
      expect(_textIn(_card(0), '50 consultas'), findsNothing);
    });

    testWidgets('por médico: nombre y apellido; sin apellido, solo el nombre', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.doctor, [
          groupOf(id: 9, name: 'Carla', lastName: 'Méndez'),
          groupOf(id: 10, name: 'Esteban'),
          groupOf(id: 11, name: 'Marta', lastName: ''),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Médico');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-groups-title'))).data,
        'Consultas por médico',
      );
      expect(_textIn(_card(0), 'Carla Méndez'), findsOneWidget);
      expect(_textIn(_card(1), 'Esteban'), findsOneWidget);
      expect(_textIn(_card(2), 'Marta'), findsOneWidget);
    });

    testWidgets('por consultorio: nombre y ubicación entre paréntesis', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.clinic, [
          groupOf(id: 3, name: 'Consultorio 3', location: 'Planta baja'),
          groupOf(id: 7, name: 'Consultorio 7'),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Consultorio');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-groups-title'))).data,
        'Consultas por consultorio',
      );
      expect(_textIn(_card(0), 'Consultorio 3 (Planta baja)'), findsOneWidget);
      expect(_textIn(_card(1), 'Consultorio 7'), findsOneWidget);
    });

    testWidgets('por fecha: dd/mm/aaaa', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.date, [
          groupOf(date: DateTime.utc(2026, 10, 5)),
          groupOf(date: DateTime.utc(2026, 10, 6)),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Fecha');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-groups-title'))).data,
        'Consultas por fecha',
      );
      expect(_textIn(_card(0), '05/10/2026'), findsOneWidget);
      expect(_textIn(_card(1), '06/10/2026'), findsOneWidget);
    });

    testWidgets('un grupo sin nombre (fuera de fecha) dice "Sin nombre"', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [groupOf(id: 3)]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Especialidad');

      expect(_textIn(_card(0), 'Sin nombre'), findsOneWidget);
    });

    testWidgets('el título y los nombres siguen a la respuesta, no al chip', (
      tester,
    ) async {
      // Se pide por médico y el servidor contesta por consultorio.
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.clinic, [
          groupOf(id: 3, name: 'Consultorio 3', location: 'Planta baja'),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Médico');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-groups-title'))).data,
        'Consultas por consultorio',
      );
      expect(_textIn(_card(0), 'Consultorio 3 (Planta baja)'), findsOneWidget);
    });

    testWidgets('las tarjetas se muestran debajo de las barras y no las '
        'reemplazan', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 3, name: 'Cardiología'),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Especialidad');

      final chart = find.byKey(const Key('stats-status-chart'));
      expect(chart, findsOneWidget);
      expect(
        tester.getTopLeft(_card(0)).dy,
        greaterThan(tester.getBottomLeft(chart).dy),
      );
    });

    testWidgets('los totales de arriba no cambian al agrupar', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 3, name: 'Cardiología'),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Especialidad');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-total-value'))).data,
        '200',
      );
      for (var i = 0; i < 7; i++) {
        expect(find.byKey(Key('stats-state-row-$i')), findsOneWidget);
      }
    });

    testWidgets('cada tarjeta tiene una sola etiqueta para el lector de '
        'pantalla', (tester) async {
      final handle = tester.ensureSemantics();
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 3, name: 'Cardiología'),
        ]),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Especialidad');

      final node = tester.getSemantics(_card(0));
      // Exactamente esto: los textos de adentro no se suman ni se repiten.
      const counts = [10, 30, 4, 1, 3, 1, 1];
      final expected = StringBuffer('Cardiología, 50 consultas');
      for (var i = 0; i < 7; i++) {
        expected.write('. ${statusLabels[i]}: ${counts[i]}');
      }
      expect(node.label, expected.toString());
      handle.dispose();
    });
  });

  group('columnas según el ancho', () {
    List<AppointmentGroup> named(int count) => [
      for (var i = 1; i <= count; i++) groupOf(id: i, name: 'Grupo $i'),
    ];

    /// El widget suelto en un contenedor de [width] px, para probar anchos que
    /// la pestaña no da (su contenido no pasa de 868 px).
    Future<void> pumpIn(
      WidgetTester tester,
      double width,
      List<AppointmentGroup> groups,
    ) async {
      tester.view.physicalSize = const Size(1400, 20000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: AppointmentGroupCards(
                    statistics: _grouped(AppointmentGrouping.specialty, groups),
                    requestedGrouping: AppointmentGrouping.specialty,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    /// Cuántas tarjetas hay en la primera fila (mismo top que la primera).
    int firstRow(WidgetTester tester, int count) {
      final top = tester.getTopLeft(_card(0)).dy;
      var n = 0;
      for (var i = 0; i < count; i++) {
        if (tester.getTopLeft(_card(i)).dy == top) n++;
      }
      return n;
    }

    testWidgets('a 1200 px de ventana la pestaña pone dos tarjetas por fila', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, named(4)),
      );
      await _pump(tester, repository, size: const Size(1200, 6000));
      await _pick(tester, 'Especialidad');

      expect(tester.takeException(), isNull);
      final first = tester.getTopLeft(_card(0));
      final second = tester.getTopLeft(_card(1));
      expect(second.dy, first.dy);
      expect(second.dx, greaterThan(first.dx));
      expect(firstRow(tester, 4), greaterThanOrEqualTo(2));
      // La tercera baja a la segunda fila, bajo la primera.
      expect(tester.getTopLeft(_card(2)).dy, greaterThan(first.dy));
      expect(tester.getTopLeft(_card(2)).dx, first.dx);
      for (var i = 0; i < 4; i++) {
        final width = tester.getSize(_card(i)).width;
        // El contenido mide 900 px: dos columnas de (900 - 12) / 2 = 444.
        expect(width, 444, reason: 'tarjeta $i');
      }
    });

    testWidgets('a 320 px hay una sola columna del ancho disponible', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, named(3)),
      );
      await _pump(tester, repository, size: const Size(320, 12000));
      await _pick(tester, 'Especialidad');

      final wrap = tester.getSize(find.byKey(const Key('stats-groups-wrap')));
      final first = tester.getTopLeft(_card(0));
      final second = tester.getTopLeft(_card(1));
      expect(second.dx, first.dx);
      expect(second.dy, greaterThan(first.dy));
      for (var i = 0; i < 3; i++) {
        expect(
          tester.getSize(_card(i)).width,
          wrap.width,
          reason: 'tarjeta $i',
        );
      }
    });

    testWidgets('a 320 px con el texto al doble no desborda ni lanza', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, named(4)),
      );
      await _pump(tester, repository, size: const Size(320, 14000), scale: 2);
      await _pick(tester, 'Especialidad');

      expect(tester.takeException(), isNull);
      expect(_cards(), findsNWidgets(4));
      expect(tester.getTopLeft(_card(1)).dx, tester.getTopLeft(_card(0)).dx);
      for (var i = 0; i < 4; i++) {
        expect(tester.getRect(_card(i)).right, lessThanOrEqualTo(320));
      }
    });

    testWidgets('con 612 px hay dos columnas y con 611, una', (tester) async {
      await pumpIn(tester, 612, named(4));
      expect(firstRow(tester, 4), 2);
      expect(tester.getSize(_card(0)).width, (612 - 12) / 2);

      await pumpIn(tester, 611, named(4));
      expect(firstRow(tester, 4), 1);
      expect(tester.getSize(_card(0)).width, 611);
    });

    testWidgets('con 924 px hay tres columnas y con 923, dos', (tester) async {
      await pumpIn(tester, 924, named(6));
      expect(firstRow(tester, 6), 3);
      expect(tester.getSize(_card(0)).width, (924 - 24) / 3);
      final lefts = {
        for (var i = 0; i < 3; i++) tester.getTopLeft(_card(i)).dx,
      };
      expect(lefts, hasLength(3));

      await pumpIn(tester, 923, named(6));
      expect(firstRow(tester, 6), 2);
    });

    testWidgets('nunca pasa de tres columnas', (tester) async {
      await pumpIn(tester, 1400, named(8));

      expect(firstRow(tester, 8), 3);
      expect(tester.getSize(_card(0)).width, (1400 - 24) / 3);
    });

    testWidgets('el orden de izquierda a derecha y de arriba a abajo es el '
        'del servidor', (tester) async {
      await pumpIn(tester, 924, named(8));

      final positions = [
        for (var i = 0; i < 8; i++) (i: i, p: tester.getTopLeft(_card(i))),
      ];
      final sorted = [...positions]
        ..sort((a, b) {
          final byRow = a.p.dy.compareTo(b.p.dy);
          return byRow != 0 ? byRow : a.p.dx.compareTo(b.p.dx);
        });
      expect([for (final e in sorted) e.i], [0, 1, 2, 3, 4, 5, 6, 7]);
      for (var i = 0; i < 8; i++) {
        expect(_textIn(_card(i), 'Grupo ${i + 1}'), findsOneWidget);
      }
    });

    testWidgets('el orden de lectura del lector de pantalla es el del '
        'servidor', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpIn(tester, 924, named(5));

      final labels = [
        for (var i = 0; i < 5; i++) tester.getSemantics(_card(i)).label,
      ];
      expect(
        [for (final l in labels) l.split(',').first],
        ['Grupo 1', 'Grupo 2', 'Grupo 3', 'Grupo 4', 'Grupo 5'],
      );
      final order = [
        for (var i = 0; i < 5; i++) tester.getSemantics(_card(i)).id,
      ];
      expect([...order]..sort(), order);
      handle.dispose();
    });

    testWidgets('con 45 grupos y ancho amplio se sigue paginando de a 20', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, named(45)),
      );
      await _pump(tester, repository, size: const Size(1200, 30000));
      await _pick(tester, 'Especialidad');

      expect(_cards(), findsNWidgets(20));
      expect(_shown(tester), 'Mostrando 20 de 45');
      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(40));
      expect(_shown(tester), 'Mostrando 40 de 45');
      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(45));
      expect(_shown(tester), 'Mostrando 45 de 45');
      expect(find.byKey(const Key('stats-groups-more')), findsNothing);
    });
  });

  group('renglones y fondo alternado', () {
    /// Una tarjeta suelta (dos grupos) bajo el tema [theme].
    Future<void> pumpCards(WidgetTester tester, {ThemeData? theme}) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppointmentGroupCards(
                statistics: _grouped(AppointmentGrouping.specialty, [
                  groupOf(id: 1, name: 'Cardiología'),
                  groupOf(id: 2, name: 'Pediatría'),
                ]),
                requestedGrouping: AppointmentGrouping.specialty,
              ),
            ),
          ),
        ),
      );
      // Un cambio de tema se anima: se espera a que termine.
      await tester.pumpAndSettle();
    }

    Finder dividers(int card) => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'stats-group-row-divider-$card-',
          ),
    );

    Finder row(int card, int i) => find.byKey(Key('stats-group-$card-row-$i'));

    Color? background(WidgetTester tester, int card, int i) =>
        (tester.widget<Container>(row(card, i)).decoration! as BoxDecoration)
            .color;

    Color dividerColor(WidgetTester tester, int card, int i) => tester
        .widget<Divider>(find.byKey(Key('stats-group-row-divider-$card-$i')))
        .color!;

    testWidgets('cada tarjeta tiene seis líneas, entre filas y ninguna en '
        'los extremos', (tester) async {
      await pumpCards(tester);

      for (var card = 0; card < 2; card++) {
        expect(dividers(card), findsNWidgets(6), reason: 'tarjeta $card');
        expect(row(card, 0), findsOneWidget);
        expect(row(card, 6), findsOneWidget);
        for (var i = 1; i <= 6; i++) {
          final line = find.byKey(Key('stats-group-row-divider-$card-$i'));
          expect(line, findsOneWidget, reason: 'línea $i');
          // Entre la fila i - 1 y la fila i.
          expect(
            tester.getTopLeft(line).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(row(card, i - 1)).dy),
          );
          expect(
            tester.getBottomLeft(line).dy,
            lessThanOrEqualTo(tester.getTopLeft(row(card, i)).dy),
          );
        }
        expect(
          find.byKey(Key('stats-group-row-divider-$card-0')),
          findsNothing,
        );
        expect(
          find.byKey(Key('stats-group-row-divider-$card-7')),
          findsNothing,
        );
      }
    });

    testWidgets('el fondo alterna: pares iguales entre sí, impares iguales '
        'entre sí y los dos grupos distintos', (tester) async {
      await pumpCards(tester);

      for (var card = 0; card < 2; card++) {
        final even = {
          for (final i in [0, 2, 4, 6]) background(tester, card, i),
        };
        final odd = {
          for (final i in [1, 3, 5]) background(tester, card, i),
        };
        expect(even, hasLength(1));
        expect(odd, hasLength(1));
        expect(even.single, isNot(odd.single));
      }
    });

    testWidgets('los colores salen del colorScheme del tema', (tester) async {
      const line = Color(0xFF123456);
      const fill = Color(0xFFABCDEF);
      await pumpCards(
        tester,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3F6FB0))
              .copyWith(outlineVariant: line, surfaceContainerHighest: fill),
        ),
      );

      expect(dividerColor(tester, 0, 1), line);
      expect(dividerColor(tester, 0, 6), line);
      final shaded = background(tester, 0, 0)!;
      expect(shaded.toARGB32() & 0x00FFFFFF, fill.toARGB32() & 0x00FFFFFF);
      // Muy tenue: translúcido, no el color pleno.
      expect(shaded.a, lessThan(0.6));
      expect(shaded.a, greaterThan(0));
    });

    testWidgets('con tema oscuro las líneas y los fondos cambian', (
      tester,
    ) async {
      const seed = Color(0xFF3F6FB0);
      await pumpCards(
        tester,
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed)),
      );
      final lightLine = dividerColor(tester, 0, 1);
      final lightFill = background(tester, 0, 0);

      await pumpCards(
        tester,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: seed,
            brightness: Brightness.dark,
          ),
        ),
      );

      expect(dividerColor(tester, 0, 1), isNot(lightLine));
      expect(background(tester, 0, 0), isNot(lightFill));
    });

    testWidgets('el número va en w600 y la etiqueta no', (tester) async {
      await pumpCards(tester);

      for (var card = 0; card < 2; card++) {
        for (var i = 0; i < 7; i++) {
          final texts = find.descendant(
            of: find.byKey(Key('stats-group-$card-state-$i')),
            matching: find.byType(Text),
          );
          expect(texts, findsNWidgets(2));
          final label = tester.widget<Text>(texts.at(0));
          final number = tester.widget<Text>(texts.at(1));
          expect(label.data, statusLabels[i]);
          expect(label.style?.fontWeight, isNot(FontWeight.w600));
          expect(number.style?.fontWeight, FontWeight.w600);
        }
      }
    });

    testWidgets('la tarjeta sigue siendo un solo nodo de lectura, sin hijos', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpCards(tester);

      final node = tester.getSemantics(_card(0));
      const counts = [10, 30, 4, 1, 3, 1, 1];
      final expected = StringBuffer('Cardiología, 50 consultas');
      for (var i = 0; i < 7; i++) {
        expected.write('. ${statusLabels[i]}: ${counts[i]}');
      }
      expect(node.label, expected.toString());
      var children = 0;
      node.visitChildren((_) {
        children++;
        return true;
      });
      expect(children, 0);
      handle.dispose();
    });

    testWidgets('a 320 px y texto al doble no desborda con renglones', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 1, name: 'Cardiología'),
          groupOf(id: 2, name: 'Pediatría'),
        ]),
      );
      await _pump(tester, repository, size: const Size(320, 12000), scale: 2);
      await _pick(tester, 'Especialidad');

      expect(tester.takeException(), isNull);
      expect(dividers(0), findsNWidgets(6));
      for (var i = 0; i < 7; i++) {
        expect(tester.getRect(row(0, i)).right, lessThanOrEqualTo(320));
        expect(tester.getRect(row(0, i)).left, greaterThanOrEqualTo(0));
      }
    });

    testWidgets('a 1200 px sigue habiendo dos columnas de 444 px', (
      tester,
    ) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, [
          groupOf(id: 1, name: 'Cardiología'),
          groupOf(id: 2, name: 'Pediatría'),
          groupOf(id: 3, name: 'Dermatología'),
        ]),
      );
      await _pump(tester, repository, size: const Size(1200, 6000));
      await _pick(tester, 'Especialidad');

      expect(tester.getTopLeft(_card(1)).dy, tester.getTopLeft(_card(0)).dy);
      expect(tester.getSize(_card(0)).width, 444);
      expect(tester.getSize(_card(1)).width, 444);
      expect(tester.getTopLeft(_card(2)).dx, tester.getTopLeft(_card(0)).dx);
    });
  });

  group('por fecha con el fake', () {
    testWidgets('la primera tarjeta es el primer día y van en orden', (
      tester,
    ) async {
      final repository = FakeAppointmentStatisticsRepository(
        latency: Duration.zero,
        clock: () => DateTime.utc(2026, 10, 14, 15),
      );
      await _pump(tester, repository, size: const Size(900, 12000));
      await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
      await tester.enterText(find.byKey(const Key('stats-to')), '20/10/2026');
      await tester.pumpAndSettle();
      await _pick(tester, 'Fecha');

      expect(_cards(), findsNWidgets(12));
      expect(_textIn(_card(0), '05/10/2026'), findsOneWidget);
      expect(_textIn(_card(11), '20/10/2026'), findsOneWidget);
      // De arriba hacia abajo, de más antiguo a más nuevo.
      final tops = [
        for (var i = 0; i < 12; i++) tester.getTopLeft(_card(i)).dy,
      ];
      expect([...tops]..sort(), tops);
      // No hay "Ver más" con menos de 21.
      expect(find.byKey(const Key('stats-groups-more')), findsNothing);
    });

    testWidgets('con más de 20 días se pagina de a 20', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.date, [
          for (var i = 0; i < 45; i++)
            groupOf(date: DateTime.utc(2026, 10, 1).add(Duration(days: i))),
        ]),
      );
      await _pump(tester, repository, size: const Size(900, 20000));
      await _pick(tester, 'Fecha');

      expect(_cards(), findsNWidgets(20));
      expect(_textIn(_card(0), '01/10/2026'), findsOneWidget);
      expect(_shown(tester), 'Mostrando 20 de 45');

      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(40));
      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(45));
      expect(_textIn(_card(44), '14/11/2026'), findsOneWidget);
      expect(find.byKey(const Key('stats-groups-more')), findsNothing);
    });
  });

  group('sin desglose y sin consultas', () {
    testWidgets('sin consultas en el período', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.doctor, const []),
      );
      await _pump(tester, repository);
      await _pick(tester, 'Médico');

      expect(
        tester.widget<Text>(find.byKey(const Key('stats-groups-empty'))).data,
        'Sin consultas en el período',
      );
      expect(_cards(), findsNothing);
      expect(find.byKey(const Key('stats-groups-more')), findsNothing);
    });

    testWidgets('si se pidió agrupar y no vienen items: aviso y resumen', (
      tester,
    ) async {
      final repository = _Repository((g) => statisticsOf());
      await _pump(tester, repository);
      await _pick(tester, 'Médico');

      expect(
        tester
            .widget<Text>(find.byKey(const Key('stats-groups-unavailable')))
            .data,
        'El desglose no está disponible por ahora',
      );
      expect(_cards(), findsNothing);
      expect(find.byKey(const Key('stats-error')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('stats-total-value'))).data,
        '200',
      );
      expect(find.byKey(const Key('stats-status-chart')), findsOneWidget);
    });
  });

  group('paginado de a 20', () {
    testWidgets('45 grupos: 20, 40, 45 y el botón desaparece', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, _specialties(45)),
      );
      await _pump(tester, repository, size: const Size(900, 20000));
      await _pick(tester, 'Especialidad');

      expect(_cards(), findsNWidgets(20));
      expect(_shown(tester), 'Mostrando 20 de 45');
      expect(find.text('Especialidad 20'), findsOneWidget);
      expect(find.text('Especialidad 21'), findsNothing);

      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(40));
      expect(_shown(tester), 'Mostrando 40 de 45');
      expect(find.text('Especialidad 40'), findsOneWidget);
      expect(find.text('Especialidad 41'), findsNothing);

      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(45));
      expect(_shown(tester), 'Mostrando 45 de 45');
      expect(find.byKey(const Key('stats-groups-more')), findsNothing);
    });

    testWidgets('exactamente 20 grupos: sin botón', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, _specialties(20)),
      );
      await _pump(tester, repository, size: const Size(900, 20000));
      await _pick(tester, 'Especialidad');

      expect(_cards(), findsNWidgets(20));
      expect(find.byKey(const Key('stats-groups-more')), findsNothing);
    });

    testWidgets('al cambiar de agrupación vuelve a 20', (tester) async {
      final repository = _Repository(
        (g) => _grouped(g ?? AppointmentGrouping.specialty, _specialties(45)),
      );
      await _pump(tester, repository, size: const Size(900, 20000));
      await _pick(tester, 'Especialidad');
      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(40));

      await _pick(tester, 'Médico');

      expect(_cards(), findsNWidgets(20));
      expect(_shown(tester), 'Mostrando 20 de 45');
    });

    testWidgets('al volver a consultar vuelve a 20', (tester) async {
      final repository = _Repository(
        (g) => _grouped(AppointmentGrouping.specialty, _specialties(45)),
      );
      await _pump(tester, repository, size: const Size(900, 20000));
      await _pick(tester, 'Especialidad');
      await tester.tap(find.byKey(const Key('stats-groups-more')));
      await tester.pumpAndSettle();
      expect(_cards(), findsNWidgets(40));

      await tester.ensureVisible(find.byKey(const Key('stats-consult')));
      await tester.tap(find.byKey(const Key('stats-consult')));
      await tester.pumpAndSettle();

      expect(_cards(), findsNWidgets(20));
    });
  });

  testWidgets('a 320 px con el texto al doble no desborda y se ve todo', (
    tester,
  ) async {
    final repository = _Repository(
      (g) => _grouped(AppointmentGrouping.clinic, [
        groupOf(id: 3, name: 'Consultorio 3', location: 'Planta baja'),
        groupOf(id: 7, name: 'Consultorio 7', location: 'Piso 1'),
        groupOf(id: 12, name: 'Consultorio 12', location: 'Piso 2'),
        groupOf(
          id: 13,
          name: 'Consultorio de especialidades',
          location: 'Subsuelo',
        ),
      ]),
    );
    await _pump(tester, repository, size: const Size(320, 12000), scale: 2);
    await _pick(tester, 'Consultorio');

    expect(tester.takeException(), isNull);
    expect(_cards(), findsNWidgets(4));
    for (var c = 0; c < 4; c++) {
      expect(tester.getRect(_card(c)).right, lessThanOrEqualTo(320));
      for (var i = 0; i < 7; i++) {
        final row = find.byKey(Key('stats-group-$c-state-$i'));
        expect(_textIn(row, statusLabels[i]), findsOneWidget);
        expect(tester.getRect(row).right, lessThanOrEqualTo(320));
      }
    }
    expect(find.text('Consultorio 3 (Planta baja)'), findsOneWidget);
    expect(
      find.text('Consultorio de especialidades (Subsuelo)'),
      findsOneWidget,
    );
  });
}
