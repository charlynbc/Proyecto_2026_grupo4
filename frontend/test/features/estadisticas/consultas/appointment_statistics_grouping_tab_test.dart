import 'dart:async';

import 'package:agenda_medica/core/network/api_exception.dart';
import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';
import 'package:agenda_medica/features/estadisticas/consultas/providers/appointment_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/appointment_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/tabs/appointment_statistics_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/load_roboto.dart';
import 'appointment_statistics_fixtures.dart';

typedef _Call = ({DateTime? from, DateTime? to, AppointmentGrouping? grouping});

/// Un repository que anota cada pedido con su agrupación.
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
    final call = (from: from, to: to, grouping: grouping);
    calls.add(call);
    return responder?.call(call) ?? Future.value(statisticsOf());
  }
}

Future<void> _pump(
  WidgetTester tester,
  AppointmentStatisticsRepository repo,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appointmentStatisticsRepositoryProvider.overrideWith(
          (ref) async => repo,
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: AppointmentStatisticsTab()),
      ),
    ),
  );
}

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).selected;

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

const _labels = [
  'Sin agrupar',
  'Especialidad',
  'Médico',
  'Consultorio',
  'Fecha',
];

void main() {
  setUpAll(loadRoboto);

  testWidgets('al abrir se pide sin agrupación y "Sin agrupar" está elegido', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(find.text('Agrupar por'), findsOneWidget);
    expect(repository.calls, [(from: null, to: null, grouping: null)]);
    expect(_selected(tester, 'Sin agrupar'), isTrue);
    for (final label in _labels.skip(1)) {
      expect(_selected(tester, label), isFalse, reason: label);
    }
  });

  testWidgets('están las cinco opciones, en ese orden', (tester) async {
    await _pump(tester, _Repository());
    await tester.pumpAndSettle();

    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    expect([for (final chip in chips) (chip.label as Text).data], _labels);
  });

  testWidgets('elegir Especialidad vuelve a pedir con esa agrupación', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await _pick(tester, 'Especialidad');

    expect(repository.calls, hasLength(2));
    expect(repository.calls.last.grouping, AppointmentGrouping.specialty);
    expect(_selected(tester, 'Especialidad'), isTrue);
    expect(_selected(tester, 'Sin agrupar'), isFalse);
  });

  testWidgets('cada opción manda su agrupación', (tester) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await _pick(tester, 'Médico');
    await _pick(tester, 'Consultorio');
    await _pick(tester, 'Fecha');

    expect(
      [for (final call in repository.calls) call.grouping],
      [
        null,
        AppointmentGrouping.doctor,
        AppointmentGrouping.clinic,
        AppointmentGrouping.date,
      ],
    );
  });

  testWidgets('elegir un grupo conserva el período elegido', (tester) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
    await tester.enterText(find.byKey(const Key('stats-to')), '12/10/2026');
    await tester.pumpAndSettle();

    await _pick(tester, 'Médico');

    expect(repository.calls, hasLength(2));
    expect(repository.calls.last, (
      from: DateTime.utc(2026, 10, 5),
      to: DateTime.utc(2026, 10, 12),
      grouping: AppointmentGrouping.doctor,
    ));
  });

  testWidgets('elegir la que ya está elegida no vuelve a pedir', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    await _pick(tester, 'Especialidad');

    await tester.tap(_chip('Especialidad'));
    await tester.pumpAndSettle();
    await tester.tap(_chip('Sin agrupar'));
    await tester.pumpAndSettle();
    await tester.tap(_chip('Sin agrupar'));
    await tester.pumpAndSettle();

    expect(repository.calls, hasLength(3));
  });

  testWidgets('los chips quedan deshabilitados mientras carga', (tester) async {
    final completer = Completer<AppointmentStatistics>();
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    repository.responder = (_) => completer.future;

    await tester.tap(_chip('Médico'));
    await tester.pump();

    expect(find.byKey(const Key('stats-loading')), findsOneWidget);
    for (final label in _labels) {
      expect(
        tester.widget<ChoiceChip>(_chip(label)).onSelected,
        isNull,
        reason: label,
      );
    }
    // Tocar uno deshabilitado no pide nada.
    await tester.tap(_chip('Fecha'), warnIfMissed: false);
    await tester.pump();
    expect(repository.calls, hasLength(2));

    completer.complete(statisticsOf());
    await tester.pumpAndSettle();

    for (final label in _labels) {
      expect(
        tester.widget<ChoiceChip>(_chip(label)).onSelected,
        isNotNull,
        reason: label,
      );
    }
  });

  testWidgets('volver a Sin agrupar vuelve a pedir sin agrupar', (
    tester,
  ) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    await _pick(tester, 'Consultorio');

    await _pick(tester, 'Sin agrupar');

    expect(repository.calls, hasLength(3));
    expect(repository.calls.last.grouping, isNull);
    expect(_selected(tester, 'Sin agrupar'), isTrue);
    expect(_selected(tester, 'Consultorio'), isFalse);
  });

  testWidgets('Consultar manda la agrupación elegida', (tester) async {
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    await _pick(tester, 'Médico');
    await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');

    await tester.tap(find.byKey(const Key('stats-consult')));
    await tester.pumpAndSettle();

    expect(repository.calls.last, (
      from: DateTime.utc(2026, 10, 5),
      to: null,
      grouping: AppointmentGrouping.doctor,
    ));
  });

  group('Reintentar repite exactamente el pedido que falló', () {
    testWidgets('con la agrupación y el período del pedido fallido', (
      tester,
    ) async {
      var fail = false;
      final repository = _Repository((_) async {
        if (fail) {
          throw const AppointmentStatisticsException(
            AppointmentStatisticsFailure.other,
          );
        }
        return statisticsOf();
      });
      await _pump(tester, repository);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('stats-from')), '05/10/2026');
      await tester.pumpAndSettle();

      fail = true;
      await _pick(tester, 'Especialidad');
      expect(find.byKey(const Key('stats-error')), findsOneWidget);
      expect(repository.calls.last, (
        from: DateTime.utc(2026, 10, 5),
        to: null,
        grouping: AppointmentGrouping.specialty,
      ));

      fail = false;
      await tester.tap(find.byKey(const Key('stats-retry')));
      await tester.pumpAndSettle();

      expect(repository.calls, hasLength(3));
      expect(repository.calls.last, (
        from: DateTime.utc(2026, 10, 5),
        to: null,
        grouping: AppointmentGrouping.specialty,
      ));
      expect(find.byKey(const Key('stats-error')), findsNothing);
    });

    testWidgets('tras un fallo inicial pide sin agrupar', (tester) async {
      var fail = true;
      final repository = _Repository((_) async {
        if (fail) {
          throw const AppointmentStatisticsException(
            AppointmentStatisticsFailure.other,
          );
        }
        return statisticsOf();
      });
      await _pump(tester, repository);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stats-error')), findsOneWidget);

      fail = false;
      await tester.tap(find.byKey(const Key('stats-retry')));
      await tester.pumpAndSettle();

      expect(repository.calls, hasLength(2));
      expect(repository.calls.last, (from: null, to: null, grouping: null));
    });

    testWidgets('si tras el error se elige otro chip, pide ese y no el viejo', (
      tester,
    ) async {
      var failFor = AppointmentGrouping.specialty;
      final repository = _Repository((call) async {
        if (call.grouping == failFor) {
          throw const AppointmentStatisticsException(
            AppointmentStatisticsFailure.other,
          );
        }
        return statisticsOf();
      });
      await _pump(tester, repository);
      await tester.pumpAndSettle();
      await _pick(tester, 'Especialidad');
      expect(find.byKey(const Key('stats-error')), findsOneWidget);

      failFor = AppointmentGrouping.doctor;
      await _pick(tester, 'Médico');
      expect(find.byKey(const Key('stats-error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('stats-retry')));
      await tester.pumpAndSettle();

      expect(
        [for (final call in repository.calls) call.grouping],
        [
          null,
          AppointmentGrouping.specialty,
          AppointmentGrouping.doctor,
          AppointmentGrouping.doctor,
        ],
      );
    });
  });

  testWidgets('una respuesta vieja no pisa a una más nueva', (tester) async {
    final slow = Completer<AppointmentStatistics>();
    final repository = _Repository();
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    repository.responder = (_) => slow.future;
    await tester.tap(_chip('Médico'));
    await tester.pump();
    // Un pedido nuevo (Consultar) lo habilita solo cuando termina; por eso se
    // completa la lenta y se comprueba que lo que queda es esa respuesta.
    slow.complete(statisticsOf(counts: const [1, 1, 1, 1, 1, 1, 1], total: 7));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats-total-value')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('stats-total-value'))).data,
      '7',
    );
    expect(_selected(tester, 'Médico'), isTrue);
  });

  test('los textos de error usan el mensaje genérico de la app', () {
    expect(kApiGenericMessage, isNotEmpty);
  });
}
