import 'dart:async';

import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:agenda_medica/features/especialidades/providers/specialties_provider.dart';
import 'package:agenda_medica/features/estadisticas/absences/models/absence_statistics.dart';
import 'package:agenda_medica/features/estadisticas/absences/providers/absence_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/absences/repositories/absence_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';
import 'package:agenda_medica/features/estadisticas/consultas/providers/appointment_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/appointment_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/especialidades/models/specialty_demand.dart';
import 'package:agenda_medica/features/estadisticas/especialidades/providers/specialty_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/especialidades/repositories/specialty_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/referrals/models/referral_statistics.dart';
import 'package:agenda_medica/features/estadisticas/referrals/providers/referral_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/referrals/repositories/referral_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/screens/statistics_screen.dart';
import 'package:agenda_medica/features/estadisticas/tabs/absence_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/tabs/appointment_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/tabs/referral_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/tabs/shift_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/tabs/specialty_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/tabs/time_slot_statistics_tab.dart';
import 'package:agenda_medica/features/estadisticas/time_slots/models/time_slot_statistics.dart';
import 'package:agenda_medica/features/estadisticas/time_slots/providers/time_slot_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/time_slots/repositories/time_slot_statistics_repository.dart';
import 'package:agenda_medica/features/estadisticas/turnos/models/shift_utilization.dart';
import 'package:agenda_medica/features/estadisticas/turnos/providers/shift_statistics_provider.dart';
import 'package:agenda_medica/features/estadisticas/turnos/repositories/shift_statistics_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'consultas/appointment_statistics_fixtures.dart' show statusKeys;

/// Conservar el State de cada pestaña: al cambiar de pestaña y volver no se
/// pierden el período ni los filtros, y no se vuelve a pedir al servidor.

final _serverFrom = DateTime.utc(2026, 10, 1);
final _serverTo = DateTime.utc(2026, 10, 31);
final _chosenFrom = DateTime.utc(2026, 10, 5);
final _chosenTo = DateTime.utc(2026, 10, 12);

/// Lo que todos los repositories falsos comparten: cuenta los pedidos, puede
/// retener la respuesta con [gate] y contesta con el período pedido (`echo`)
/// o siempre con el del servidor.
mixin _Recorder {
  final periods = <({DateTime? from, DateTime? to})>[];
  final extras = <Object?>[];
  Completer<void>? gate;
  bool echo = true;

  int get calls => periods.length;

  Future<({DateTime from, DateTime to})> answer(
    DateTime? from,
    DateTime? to, [
    Object? extra,
  ]) async {
    periods.add((from: from, to: to));
    extras.add(extra);
    await gate?.future;
    return echo
        ? (from: from ?? _serverFrom, to: to ?? _serverTo)
        : (from: _serverFrom, to: _serverTo);
  }
}

class _Specialties with _Recorder implements SpecialtyStatisticsRepository {
  @override
  Future<SpecialtyDemand> demand({DateTime? from, DateTime? to}) async {
    final p = await answer(from, to);
    return SpecialtyDemand(from: p.from, to: p.to, items: const []);
  }
}

class _Shifts with _Recorder implements ShiftStatisticsRepository {
  @override
  Future<ShiftUtilization> utilization({DateTime? from, DateTime? to}) async {
    final p = await answer(from, to);
    return ShiftUtilization(from: p.from, to: p.to, items: const []);
  }
}

class _Appointments with _Recorder implements AppointmentStatisticsRepository {
  @override
  Future<AppointmentStatistics> statistics({
    DateTime? from,
    DateTime? to,
    AppointmentGrouping? grouping,
  }) async {
    final p = await answer(from, to, grouping);
    return AppointmentStatistics(
      from: p.from,
      to: p.to,
      counts: {for (final key in statusKeys) key: 1},
      total: statusKeys.length,
      cancelledBySocio: 1,
      percentage: 10.0,
      percentageText: '10 %',
    );
  }
}

class _Absences with _Recorder implements AbsenceStatisticsRepository {
  @override
  Future<AbsenceStatistics> statistics({
    DateTime? from,
    DateTime? to,
    required AbsenceGrouping grouping,
  }) async {
    final p = await answer(from, to, grouping);
    return AbsenceStatistics(
      from: p.from,
      to: p.to,
      groupedBy: grouping.apiValue,
      items: const [],
    );
  }
}

class _Referrals with _Recorder implements ReferralStatisticsRepository {
  @override
  Future<ReferralStatistics> statistics({
    DateTime? from,
    DateTime? to,
    int? specialtyId,
  }) async {
    final p = await answer(from, to, specialtyId);
    return ReferralStatistics(from: p.from, to: p.to, items: const []);
  }
}

class _Slots with _Recorder implements TimeSlotStatisticsRepository {
  @override
  Future<TimeSlotStatistics> statistics({
    DateTime? from,
    DateTime? to,
    int? specialtyId,
    required TimeSlotView view,
  }) async {
    final p = await answer(from, to, (view: view, specialtyId: specialtyId));
    return TimeSlotStatistics(from: p.from, to: p.to, cells: const []);
  }
}

/// Los seis repositories falsos de una prueba.
class _Repositories {
  final specialties = _Specialties();
  final shifts = _Shifts();
  final appointments = _Appointments();
  final absences = _Absences();
  final referrals = _Referrals();
  final slots = _Slots();
}

/// Una pestaña: su widget, la key de su botón y su repository.
typedef _Case = ({
  String name,
  Type tab,
  String tabKey,
  _Recorder Function(_Repositories) repo,
});

final List<_Case> _cases = [
  (
    name: 'Demanda por especialidad',
    tab: SpecialtyStatisticsTab,
    tabKey: 'stats-tab-specialties',
    repo: (r) => r.specialties,
  ),
  (
    name: 'Utilización por turno',
    tab: ShiftStatisticsTab,
    tabKey: 'stats-tab-shifts',
    repo: (r) => r.shifts,
  ),
  (
    name: 'Consultas por estado',
    tab: AppointmentStatisticsTab,
    tabKey: 'stats-tab-appointments',
    repo: (r) => r.appointments,
  ),
  (
    name: 'Inasistencias',
    tab: AbsenceStatisticsTab,
    tabKey: 'stats-tab-absences',
    repo: (r) => r.absences,
  ),
  (
    name: 'Pases',
    tab: ReferralStatisticsTab,
    tabKey: 'stats-tab-referrals',
    repo: (r) => r.referrals,
  ),
  (
    name: 'Franjas',
    tab: TimeSlotStatisticsTab,
    tabKey: 'stats-tab-time-slots',
    repo: (r) => r.slots,
  ),
];

/// La pantalla con los seis repositories falsos. Antes de montarla, [setUp]
/// deja preparados los repositories (por ejemplo, para retener respuestas).
Future<_Repositories> _pump(
  WidgetTester tester, {
  void Function(_Repositories)? setUp,
}) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repos = _Repositories();
  setUp?.call(repos);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        specialtyStatisticsRepositoryProvider.overrideWith(
          (ref) async => repos.specialties,
        ),
        shiftStatisticsRepositoryProvider.overrideWith(
          (ref) async => repos.shifts,
        ),
        appointmentStatisticsRepositoryProvider.overrideWith(
          (ref) async => repos.appointments,
        ),
        absenceStatisticsRepositoryProvider.overrideWith(
          (ref) async => repos.absences,
        ),
        referralStatisticsRepositoryProvider.overrideWith(
          (ref) async => repos.referrals,
        ),
        timeSlotStatisticsRepositoryProvider.overrideWith(
          (ref) async => repos.slots,
        ),
        specialtiesProvider.overrideWith(
          (ref) async => [
            const Specialty(
              id: 3,
              name: 'Medicina general',
              requiresReferral: false,
            ),
          ],
        ),
      ],
      child: const MaterialApp(home: StatisticsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repos;
}

/// Abre la pestaña de la barra con la key [key].
Future<void> _openTab(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Lo que se busca siempre dentro de la pestaña [tab]: las keys de Desde,
/// Hasta, Consultar y cargando se repiten en las seis.
Finder _in(Type tab, Finder matching) =>
    find.descendant(of: find.byType(tab), matching: matching);

Finder _key(Type tab, String key) => _in(tab, find.byKey(Key(key)));

String _fieldText(WidgetTester tester, Type tab, String key) => tester
    .widget<EditableText>(
      find.descendant(of: _key(tab, key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

/// Escribe el período 05/10/2026 a 12/10/2026 y consulta.
Future<void> _consultChosenPeriod(WidgetTester tester, Type tab) async {
  await tester.enterText(_key(tab, 'stats-from'), '05/10/2026');
  await tester.enterText(_key(tab, 'stats-to'), '12/10/2026');
  await tester.tap(_key(tab, 'stats-consult'));
  await tester.pumpAndSettle();
}

/// Va a otra pestaña (una distinta de [from]) y vuelve a [from].
///
/// Antes quita el foco, como pasa al tocar una pestaña en el navegador: un
/// campo con foco hace que Flutter conserve la página por su cuenta, y eso
/// taparía el defecto.
Future<void> _leaveAndComeBack(WidgetTester tester, _Case from) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final other = _cases.firstWhere((c) => c.tab != from.tab);
  await _openTab(tester, other.tabKey);
  await _openTab(tester, from.tabKey);
}

void main() {
  group('al volver a una pestaña no se pierde el período', () {
    for (final c in _cases) {
      testWidgets('${c.name}: primera visita un pedido; consultar y volver '
          'no pide otra vez y conserva Desde y Hasta', (tester) async {
        final repos = await _pump(tester);
        if (c.tabKey != 'stats-tab-specialties') {
          await _openTab(tester, c.tabKey);
        }
        final repo = c.repo(repos);
        expect(repo.calls, 1);

        await _consultChosenPeriod(tester, c.tab);
        expect(repo.calls, 2);
        expect(_fieldText(tester, c.tab, 'stats-from'), '05/10/2026');
        expect(_fieldText(tester, c.tab, 'stats-to'), '12/10/2026');

        await _leaveAndComeBack(tester, c);

        expect(repo.calls, 2);
        expect(_fieldText(tester, c.tab, 'stats-from'), '05/10/2026');
        expect(_fieldText(tester, c.tab, 'stats-to'), '12/10/2026');
      });
    }
  });

  group('la próxima consulta manda lo elegido y no lo del servidor', () {
    for (final c in _cases) {
      testWidgets(c.name, (tester) async {
        final repos = await _pump(
          tester,
          setUp: (r) {
            for (final x in _cases) {
              x.repo(r).echo = false;
            }
          },
        );
        if (c.tabKey != 'stats-tab-specialties') {
          await _openTab(tester, c.tabKey);
        }
        final repo = c.repo(repos);

        await _consultChosenPeriod(tester, c.tab);
        // El servidor contestó con otro período y es el que se ve.
        expect(_fieldText(tester, c.tab, 'stats-from'), '01/10/2026');
        await _leaveAndComeBack(tester, c);
        await tester.tap(_key(c.tab, 'stats-consult'));
        await tester.pumpAndSettle();

        expect(repo.calls, 3);
        expect(repo.periods.last, (from: _chosenFrom, to: _chosenTo));
      });
    }
  });

  testWidgets('Consultas por estado: la agrupación Médico sigue elegida al '
      'volver', (tester) async {
    final repos = await _pump(tester);
    await _openTab(tester, 'stats-tab-appointments');
    final chip = _in(
      AppointmentStatisticsTab,
      find.widgetWithText(ChoiceChip, 'Médico'),
    );
    expect(repos.appointments.extras.last, isNull);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(repos.appointments.calls, 2);
    expect(repos.appointments.extras.last, AppointmentGrouping.doctor);

    await _leaveAndComeBack(tester, _cases[2]);

    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    expect(
      tester
          .widget<ChoiceChip>(
            _in(
              AppointmentStatisticsTab,
              find.widgetWithText(ChoiceChip, 'Sin agrupar'),
            ),
          )
          .selected,
      isFalse,
    );
    // Volver no pide de nuevo.
    expect(repos.appointments.calls, 2);

    // Lo que se manda al servidor también es lo elegido.
    await tester.tap(_key(AppointmentStatisticsTab, 'stats-consult'));
    await tester.pumpAndSettle();
    expect(repos.appointments.calls, 3);
    expect(repos.appointments.extras.last, AppointmentGrouping.doctor);
  });

  testWidgets('Inasistencias: la agrupación Médico sigue elegida al volver', (
    tester,
  ) async {
    final repos = await _pump(tester);
    await _openTab(tester, 'stats-tab-absences');
    final chip = _in(
      AbsenceStatisticsTab,
      find.widgetWithText(ChoiceChip, 'Médico'),
    );
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(repos.absences.calls, 2);
    expect(repos.absences.extras.last, AbsenceGrouping.doctor);

    await _leaveAndComeBack(tester, _cases[3]);

    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    expect(
      tester
          .widget<ChoiceChip>(
            _in(
              AbsenceStatisticsTab,
              find.widgetWithText(ChoiceChip, 'Especialidad'),
            ),
          )
          .selected,
      isFalse,
    );
    expect(repos.absences.calls, 2);

    // Lo que se manda al servidor también es lo elegido.
    await tester.tap(_key(AbsenceStatisticsTab, 'stats-consult'));
    await tester.pumpAndSettle();
    expect(repos.absences.calls, 3);
    expect(repos.absences.extras.last, AbsenceGrouping.doctor);
  });

  testWidgets('Pases: la especialidad elegida sigue elegida al volver', (
    tester,
  ) async {
    final repos = await _pump(tester);
    await _openTab(tester, 'stats-tab-referrals');
    await tester.tap(_in(ReferralStatisticsTab, find.text('Todas')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medicina general').last);
    await tester.pumpAndSettle();
    expect(repos.referrals.calls, 2);
    expect(repos.referrals.extras.last, 3);

    await _leaveAndComeBack(tester, _cases[4]);

    expect(
      _in(ReferralStatisticsTab, find.text('Medicina general')),
      findsOneWidget,
    );
    expect(_in(ReferralStatisticsTab, find.text('Todas')), findsNothing);
    expect(repos.referrals.calls, 2);

    // Lo que se manda al servidor también es lo elegido.
    await tester.tap(_key(ReferralStatisticsTab, 'stats-consult'));
    await tester.pumpAndSettle();
    expect(repos.referrals.calls, 3);
    expect(repos.referrals.extras.last, 3);
  });

  testWidgets('Franjas: la vista Llegadas y la especialidad siguen elegidas '
      'al volver', (tester) async {
    final repos = await _pump(tester);
    await _openTab(tester, 'stats-tab-time-slots');
    await tester.tap(_in(TimeSlotStatisticsTab, find.text('Llegadas')));
    await tester.pumpAndSettle();
    await tester.tap(_in(TimeSlotStatisticsTab, find.text('Todas')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medicina general').last);
    await tester.pumpAndSettle();
    expect(repos.slots.calls, 3);
    expect(repos.slots.extras.last, (
      view: TimeSlotView.arrivals,
      specialtyId: 3,
    ));

    await _leaveAndComeBack(tester, _cases[5]);

    expect(
      tester
          .widget<ChoiceChip>(
            _in(
              TimeSlotStatisticsTab,
              find.widgetWithText(ChoiceChip, 'Llegadas'),
            ),
          )
          .selected,
      isTrue,
    );
    expect(
      _in(TimeSlotStatisticsTab, find.text('Medicina general')),
      findsOneWidget,
    );
    expect(repos.slots.calls, 3);

    // Lo que se manda al servidor también es lo elegido.
    await tester.tap(_key(TimeSlotStatisticsTab, 'stats-consult'));
    await tester.pumpAndSettle();
    expect(repos.slots.calls, 4);
    expect(repos.slots.extras.last, (
      view: TimeSlotView.arrivals,
      specialtyId: 3,
    ));
  });

  group('una respuesta en vuelo no se pierde al cambiar de pestaña', () {
    for (final c in _cases) {
      testWidgets(c.name, (tester) async {
        final gate = Completer<void>();
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
        final repos = await _pump(tester, setUp: (r) => c.repo(r).gate = gate);
        final repo = c.repo(repos);
        if (c.tabKey != 'stats-tab-specialties') {
          await _openTab(tester, c.tabKey);
        }
        expect(repo.calls, 1);
        expect(_key(c.tab, 'stats-loading'), findsOneWidget);

        await _leaveAndComeBack(tester, c);
        expect(repo.calls, 1);
        expect(_key(c.tab, 'stats-loading'), findsOneWidget);

        gate.complete();
        await tester.pumpAndSettle();

        expect(repo.calls, 1);
        expect(_key(c.tab, 'stats-loading'), findsNothing);
        expect(_key(c.tab, 'stats-period-label'), findsOneWidget);
      });
    }
  });
}
