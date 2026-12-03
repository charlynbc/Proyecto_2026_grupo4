import 'dart:async';

import 'package:agenda_medica/core/network/api_exception.dart';
import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';
import 'package:agenda_medica/features/estadisticas/consultas/providers/appointment_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/appointment_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/fake_appointment_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/tabs/appointment_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/consultas/widgets/appointment_summary_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/load_roboto.dart';
import 'appointment_statistics_fixtures.dart';

typedef _Call = ({DateTime? from, DateTime? to});

class _Repository implements AppointmentStatisticsRepository {
  _Repository([this.responder]);

  Future<AppointmentStatistics> Function(_Call call)? responder;
  final calls = <_Call>[];

  @override
  Future<AppointmentStatistics> statistics({
    DateTime? from,
    DateTime? to,
    AppointmentGrouping? grouping,
  }) {
    final call = (from: from, to: to);
    calls.add(call);
    return responder?.call(call) ?? Future.value(statisticsOf());
  }
}

Future<void> _pump(
  WidgetTester tester,
  AppointmentStatisticsRepository repository, {
  Size size = const Size(900, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appointmentStatisticsRepositoryProvider.overrideWith(
          (ref) async => repository,
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: AppointmentStatisticsTab()),
      ),
    ),
  );
}

String _fieldText(WidgetTester tester, String key) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;

Future<void> _consult(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('stats-consult')));
  await tester.pumpAndSettle();
}

/// El aviso de error: el propio `Text` lleva la key `stats-error`.
Finder _errorWith(String message) => find.byWidgetPredicate(
  (w) => w is Text && w.key == const Key('stats-error') && w.data == message,
);

Finder _row(int index) => find.byKey(Key('stats-state-row-$index'));

Finder _in(Finder container, String text) =>
    find.descendant(of: container, matching: find.text(text));

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// Cuánto de la pista ocupa la barra de cada estado (0 si no se dibuja).
List<double> _fractions(WidgetTester tester) => [
  for (var i = 0; i < 7; i++)
    find.byKey(Key('stats-state-fill-$i')).evaluate().isEmpty
        ? 0
        : tester.getSize(find.byKey(Key('stats-state-fill-$i'))).width /
              tester.getSize(find.byKey(Key('stats-state-track-$i'))).width,
];

void main() {
  setUpAll(loadRoboto);

  testWidgets(
    'al abrir consulta una vez sin parámetros y muestra el cargando',
    (tester) async {
      final completer = Completer<AppointmentStatistics>();
      final repository = _Repository((_) => completer.future);
      await _pump(tester, repository);
      await tester.pump();

      expect(find.byKey(const Key('stats-loading')), findsOneWidget);
      expect(find.text('Calculando estadísticas'), findsOneWidget);
      expect(repository.calls, hasLength(1));
      expect(repository.calls.single, (from: null, to: null));

      completer.complete(statisticsOf());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stats-loading')), findsNothing);
      expect(repository.calls, hasLength(1));
    },
  );

  testWidgets('tras cargar muestra el período de los datos', (tester) async {
    await _pump(tester, _Repository());
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('stats-period-label'))).data,
      'Datos del 01/10/2026 al 31/10/2026',
    );
  });

  testWidgets(
    'el período de los datos no cambia aunque los campos tengan otras fechas y la pantalla se reconstruya',
    (tester) async {
      await _pump(tester, _Repository());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('stats-from')), '20/10/2026');
      await tester.enterText(find.byKey(const Key('stats-to')), '05/10/2026');
      await _consult(tester);

      expect(find.byKey(const Key('stats-period-error')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('stats-period-label'))).data,
        'Datos del 01/10/2026 al 31/10/2026',
      );
    },
  );

  testWidgets('el período queda encima del resultado', (tester) async {
    await _pump(tester, _Repository());
    await tester.pumpAndSettle();

    expect(
      tester.getBottomLeft(find.byKey(const Key('stats-period-label'))).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byType(AppointmentSummaryCards)).dy,
      ),
    );
  });

  testWidgets('si una consulta posterior falla no muestra el período', (
    tester,
  ) async {
    var calls = 0;
    final repository = _Repository((_) async {
      if (calls++ == 0) return statisticsOf();
      throw const ApiException();
    });
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats-period-label')), findsOneWidget);

    await _consult(tester);

    expect(find.byKey(const Key('stats-error')), findsOneWidget);
    expect(find.byKey(const Key('stats-period-label')), findsNothing);
  });

  testWidgets('mientras una nueva consulta carga no muestra el texto', (
    tester,
  ) async {
    final completer = Completer<AppointmentStatistics>();
    var calls = 0;
    final repository = _Repository((_) {
      if (calls++ == 0) return Future.value(statisticsOf());
      return completer.future;
    });
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats-period-label')), findsOneWidget);

    await tester.tap(find.byKey(const Key('stats-consult')));
    await tester.pump();

    expect(find.byKey(const Key('stats-loading')), findsOneWidget);
    expect(find.byKey(const Key('stats-period-label')), findsNothing);

    completer.complete(statisticsOf());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats-period-label')), findsOneWidget);
  });

  testWidgets('editar Desde sin consultar no cambia el texto del período', (
    tester,
  ) async {
    await _pump(tester, _Repository());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('stats-from')), '01/01/2026');

    expect(
      tester.widget<Text>(find.byKey(const Key('stats-period-label'))).data,
      'Datos del 01/10/2026 al 31/10/2026',
    );
  });

  testWidgets('Consultar con otro Desde cambia el texto a la respuesta', (
    tester,
  ) async {
    final repository = _Repository((call) async {
      final response = statisticsOf();
      return AppointmentStatistics(
        from: call.from ?? DateTime.utc(2026, 10, 1),
        to: call.to ?? DateTime.utc(2026, 10, 31),
        counts: response.counts,
        total: response.total,
        cancelledBySocio: response.cancelledBySocio,
        percentage: response.percentage,
        percentageText: response.percentageText,
      );
    });
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
    await _consult(tester);

    expect(
      tester.widget<Text>(find.byKey(const Key('stats-period-label'))).data,
      'Datos del 05/10/2026 al 31/10/2026',
    );
  });

  testWidgets('mientras carga no muestra el texto', (tester) async {
    final completer = Completer<AppointmentStatistics>();
    final repository = _Repository((_) => completer.future);
    await _pump(tester, repository);
    await tester.pump();

    expect(find.byKey(const Key('stats-period-label')), findsNothing);

    completer.complete(statisticsOf());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats-period-label')), findsOneWidget);
  });

  testWidgets('si hay error no muestra el texto', (tester) async {
    final repository = _Repository((_) async => throw const ApiException());
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats-period-label')), findsNothing);
    expect(find.byKey(const Key('stats-error')), findsOneWidget);
  });

  group('tarjetas', () {
    testWidgets('muestran el total y la tasa del servidor', (tester) async {
      await _pump(tester, _Repository());
      await tester.pumpAndSettle();

      expect(
        find.text('Consultas del período (por fecha de consulta)'),
        findsOneWidget,
      );
      expect(find.text('Tasa de cancelación por el socio'), findsOneWidget);
      expect(_textOf(tester, 'stats-total-value'), '200');
      expect(_textOf(tester, 'stats-rate-value'), '10 %');
    });

    testWidgets('el subtítulo de la tasa dice cuántas de cuántas', (
      tester,
    ) async {
      await _pump(tester, _Repository());
      await tester.pumpAndSettle();

      expect(_textOf(tester, 'stats-rate-subtitle'), '20 de 200 consultas');
      expect(find.text('20 de 200 consultas'), findsOneWidget);
      expect(find.text('Sin datos si el total es cero'), findsNothing);
    });

    testWidgets('el total es el que manda el servidor, no la suma', (
      tester,
    ) async {
      final repository = _Repository((_) async => statisticsOf(total: 201));
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(_textOf(tester, 'stats-total-value'), '201');
    });

    testWidgets('el subtítulo usa el total del servidor, no la suma', (
      tester,
    ) async {
      final repository = _Repository((_) async => statisticsOf(total: 201));
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(_textOf(tester, 'stats-rate-subtitle'), '20 de 201 consultas');
    });

    testWidgets('el subtítulo usa las canceladas por el socio del servidor', (
      tester,
    ) async {
      final repository = _Repository(
        (_) async => statisticsOf(cancelled: 7, total: 90),
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(_textOf(tester, 'stats-rate-subtitle'), '7 de 90 consultas');
    });

    testWidgets('el texto de la tasa se muestra tal cual', (tester) async {
      final repository = _Repository(
        (_) async => statisticsOf(percentage: 9.38, percentageText: '9.38 %'),
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(_textOf(tester, 'stats-rate-value'), '9.38 %');
    });
  });

  group('gráfico por estado', () {
    testWidgets('muestra los siete estados con su cantidad en el orden fijo', (
      tester,
    ) async {
      await _pump(tester, _Repository());
      await tester.pumpAndSettle();

      const counts = ['40', '110', '20', '8', '14', '5', '3'];
      for (var i = 0; i < 7; i++) {
        expect(_in(_row(i), statusLabels[i]), findsOneWidget, reason: '$i');
        expect(_in(_row(i), counts[i]), findsOneWidget, reason: '$i');
      }
      expect(_row(7), findsNothing);
      final tops = [for (var i = 0; i < 7; i++) tester.getTopLeft(_row(i)).dy];
      expect(tops, [...tops]..sort());
    });

    testWidgets('las barras comparten la escala: 40, 110, 20, 8, 14, 5 y 3', (
      tester,
    ) async {
      await _pump(tester, _Repository());
      await tester.pumpAndSettle();

      // La mayor (110) ocupa toda la pista; las demás, su parte de 110.
      const expected = [
        40 / 110,
        1.0,
        20 / 110,
        8 / 110,
        14 / 110,
        5 / 110,
        3 / 110,
      ];
      final actual = _fractions(tester);
      for (var i = 0; i < 7; i++) {
        expect(actual[i], closeTo(expected[i], 0.005), reason: 'estado $i');
      }
    });

    testWidgets('ya no hay lista debajo: cada estado aparece una sola vez y '
        'quedan solo las dos tarjetas de arriba', (tester) async {
      await _pump(tester, _Repository());
      await tester.pumpAndSettle();

      expect(find.byType(Card), findsNWidgets(2));
      for (final label in statusLabels) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('110'), findsOneWidget);
    });

    testWidgets('con total cero muestra todo en cero y sin barras', (
      tester,
    ) async {
      final repository = FakeAppointmentStatisticsRepository(
        latency: Duration.zero,
        clock: () => DateTime.utc(2026, 10, 14, 15),
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
      await tester.enterText(find.byKey(const Key('stats-to')), '05/10/2026');
      await _consult(tester);

      expect(_textOf(tester, 'stats-total-value'), '0');
      expect(_textOf(tester, 'stats-rate-value'), 'Sin datos');
      expect(_textOf(tester, 'stats-rate-subtitle'), '0 de 0 consultas');
      expect(_fractions(tester), [0, 0, 0, 0, 0, 0, 0]);
      expect(
        tester.widget<Text>(find.byKey(const Key('stats-period-label'))).data,
        'Datos del 05/10/2026 al 05/10/2026',
      );
      for (var i = 0; i < 7; i++) {
        expect(_in(_row(i), '0'), findsOneWidget, reason: '$i');
      }
    });
  });

  testWidgets('llena Desde y Hasta con la respuesta y muestra el texto', (
    tester,
  ) async {
    await _pump(tester, _Repository());
    await tester.pumpAndSettle();

    expect(_fieldText(tester, 'stats-from'), '01/10/2026');
    expect(_fieldText(tester, 'stats-to'), '31/10/2026');
    expect(find.text('Por defecto: mes en curso'), findsOneWidget);
  });

  testWidgets('Consultar sin tocar las fechas pide otra vez sin parámetros', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await _consult(tester);

    expect(repository.calls, hasLength(2));
    expect(repository.calls.last, (from: null, to: null));
  });

  testWidgets('cambiar una fecha no consulta sola', (tester) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
    await tester.pumpAndSettle();

    expect(repository.calls, hasLength(1));
  });

  testWidgets('elegir solo Desde y consultar manda solo desde', (tester) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
    await _consult(tester);

    expect(repository.calls, hasLength(2));
    expect(repository.calls.last, (from: DateTime.utc(2026, 10, 5), to: null));
  });

  testWidgets('Desde posterior a Hasta muestra el error y no consulta', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('stats-from')), '20/10/2026');
    await tester.enterText(find.byKey(const Key('stats-to')), '05/10/2026');
    await _consult(tester);

    expect(find.byKey(const Key('stats-period-error')), findsOneWidget);
    expect(
      find.text('La fecha Desde no puede ser posterior a la fecha Hasta.'),
      findsOneWidget,
    );
    expect(repository.calls, hasLength(1));
  });

  group('errores', () {
    testWidgets('un 400 muestra el mensaje del servidor', (tester) async {
      final repository = _Repository(
        (_) async => throw const AppointmentStatisticsException(
          AppointmentStatisticsFailure.validation,
          'desde debe tener formato YYYY-MM-DD',
        ),
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(_errorWith('desde debe tener formato YYYY-MM-DD'), findsOneWidget);
    });

    testWidgets('un 401 pide iniciar sesión nuevamente', (tester) async {
      final repository = _Repository(
        (_) async => throw const AppointmentStatisticsException(
          AppointmentStatisticsFailure.unauthenticated,
          'Sesión vencida',
        ),
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(
        _errorWith('Tu sesión venció. Iniciá sesión nuevamente.'),
        findsOneWidget,
      );
    });

    testWidgets('un 403 avisa que falta permiso', (tester) async {
      final repository = _Repository(
        (_) async => throw const AppointmentStatisticsException(
          AppointmentStatisticsFailure.forbidden,
          'Sin permiso',
        ),
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(
        _errorWith('Tu cuenta no tiene permiso para ver las estadísticas.'),
        findsOneWidget,
      );
    });

    testWidgets('cualquier otro error muestra el mensaje genérico', (
      tester,
    ) async {
      final repository = _Repository((_) async => throw const ApiException());
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(_errorWith(kApiGenericMessage), findsOneWidget);
    });

    testWidgets('Reintentar repite la consulta fallida con sus parámetros', (
      tester,
    ) async {
      var fail = false;
      final repository = _Repository((_) async {
        if (fail) {
          throw const AppointmentStatisticsException(
            AppointmentStatisticsFailure.validation,
            'Fechas inválidas',
          );
        }
        return statisticsOf();
      });
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      fail = true;
      await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
      await _consult(tester);
      expect(find.byKey(const Key('stats-error')), findsOneWidget);
      expect(repository.calls, hasLength(2));

      fail = false;
      await tester.tap(find.byKey(const Key('stats-retry')));
      await tester.pumpAndSettle();

      expect(repository.calls, hasLength(3));
      expect(repository.calls.last, (
        from: DateTime.utc(2026, 10, 5),
        to: null,
      ));
      expect(find.byKey(const Key('stats-error')), findsNothing);
      expect(_textOf(tester, 'stats-total-value'), '200');
    });

    testWidgets('Reintentar tras un fallo inicial pide sin parámetros', (
      tester,
    ) async {
      var fail = true;
      final repository = _Repository((_) async {
        if (fail) throw const ApiException();
        return statisticsOf();
      });
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      fail = false;
      await tester.tap(find.byKey(const Key('stats-retry')));
      await tester.pumpAndSettle();

      expect(repository.calls, hasLength(2));
      expect(repository.calls.last, (from: null, to: null));
      expect(_textOf(tester, 'stats-total-value'), '200');
    });
  });

  testWidgets('a 320 px de ancho no hay desbordes', (tester) async {
    await _pump(tester, _Repository(), size: const Size(320, 2400));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_textOf(tester, 'stats-total-value'), '200');
    // Sin desplazamiento horizontal: el gráfico entra en el ancho.
    expect(find.byKey(const Key('stats-chart-scroll-hint')), findsNothing);
    expect(find.byKey(const Key('stats-period-label')), findsOneWidget);
  });

  testWidgets('a 320 px y con el texto al doble no hay desbordes y se ve '
      'todo', (tester) async {
    tester.view.physicalSize = const Size(320, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appointmentStatisticsRepositoryProvider.overrideWith(
            (ref) async => _Repository(),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(body: AppointmentStatisticsTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_textOf(tester, 'stats-total-value'), '200');
    for (var i = 0; i < 7; i++) {
      expect(_row(i), findsOneWidget, reason: 'estado $i');
      expect(tester.getRect(_row(i)).right, lessThanOrEqualTo(320));
    }
  });

  testWidgets('la tasa del servidor no se recalcula en el cliente', (
    tester,
  ) async {
    // 20 de 200 serían 10 %, pero el servidor manda "37.5 %": se muestra
    // tal cual.
    final repository = _Repository(
      (_) async => statisticsOf(percentage: 37.5, percentageText: '37.5 %'),
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(_textOf(tester, 'stats-rate-value'), '37.5 %');
    expect(find.text('10 %'), findsNothing);
    expect(_textOf(tester, 'stats-rate-subtitle'), '20 de 200 consultas');
  });
}
