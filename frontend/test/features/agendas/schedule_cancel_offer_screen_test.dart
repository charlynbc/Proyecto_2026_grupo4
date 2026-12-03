import 'package:agenda_medica/features/agenda/models/available_number.dart';
import 'package:agenda_medica/features/agendas/models/schedule_entry.dart';
import 'package:agenda_medica/features/agendas/models/schedule_page.dart';
import 'package:agenda_medica/features/agendas/providers/schedules_clock_provider.dart';
import 'package:agenda_medica/features/agendas/providers/schedules_today_provider.dart';
import 'package:agenda_medica/features/agendas/widgets/schedule_results.dart';
import 'package:agenda_medica/features/consultorios/models/clinic.dart';
import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/load_roboto.dart';

final DateTime _today = DateTime.utc(2026, 10, 26);

/// [hour]:[minute] de Uruguay (UTC-3, sin horario de verano) como instante.
DateTime _uy(int hour, int minute) =>
    DateTime.utc(2026, 10, 26, hour + 3, minute);

/// La consulta 9100 del 26/10/2026, de 10:00 a 10:20 de Uruguay.
ScheduleEntry _entry({String status = 'AGENDADA', bool? cancelable}) =>
    ScheduleEntry(
      appointmentId: 9100,
      member: const ScheduleMember(
        ci: '90000046',
        firstName: 'Ana',
        lastName: 'Fernández',
      ),
      doctor: const DoctorRef(id: 4, firstName: 'Carla', lastName: 'Méndez'),
      specialty: const Specialty(
        id: 1,
        name: 'Medicina General',
        requiresReferral: false,
      ),
      date: _today,
      startMinutes: 600,
      endMinutes: 620,
      clinic: const Clinic(
        id: 1,
        name: 'Consultorio 3',
        location: 'Planta baja',
      ),
      status: status,
      arrivedAt: null,
      cancelable: cancelable,
    );

class _Layout {
  const _Layout(this.name, this.size);

  final String name;
  final Size size;
}

const _layouts = [
  _Layout('tabla (pantalla ancha)', Size(1300, 1800)),
  _Layout('tarjeta (pantalla angosta)', Size(400, 1800)),
];

Future<void> _pump(
  WidgetTester tester,
  ScheduleEntry entry, {
  required DateTime now,
  required Size size,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: SingleChildScrollView(
            child: ScheduleResults(
              page: SchedulePage(items: [entry], page: 0, size: 20, total: 1),
            ),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        schedulesTodayProvider.overrideWithValue(_today),
        schedulesClockProvider.overrideWithValue(() => now),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _cancelButton = find.byKey(const Key('cancel-schedule-9100'));

/// Que no haya botón y tampoco ningún texto en su lugar: los dos textos que
/// se eliminaron van escritos a mano para que, si reaparece alguno, falle. La
/// celda del estado muestra solo el estado.
void _expectNothingOffered({String status = 'Agendada'}) {
  expect(_cancelButton, findsNothing);
  expect(find.byType(TextButton), findsNothing);
  expect(find.text('Cancelar'), findsNothing);
  expect(find.text('Ya empezó'), findsNothing);
  expect(find.text('Fuera de plazo'), findsNothing);
  expect(find.byKey(const Key('cancel-schedule-note-9100')), findsNothing);
  expect(find.text(status), findsOneWidget);
}

void _expectOffered() {
  expect(_cancelButton, findsOneWidget);
  expect(find.text('Cancelar'), findsOneWidget);
  expect(find.text('Ya empezó'), findsNothing);
  expect(find.text('Fuera de plazo'), findsNothing);
  expect(find.text('Agendada'), findsOneWidget);
}

void main() {
  setUpAll(loadRoboto);

  for (final layout in _layouts) {
    group(layout.name, () {
      testWidgets('agendada que no empezó y con el campo ausente: Cancelar', (
        tester,
      ) async {
        await _pump(tester, _entry(), now: _uy(8, 0), size: layout.size);

        _expectOffered();
      });

      testWidgets('agendada que no empezó y con cancelable en verdadero: '
          'Cancelar', (tester) async {
        await _pump(
          tester,
          _entry(cancelable: true),
          now: _uy(8, 0),
          size: layout.size,
        );

        _expectOffered();
      });

      testWidgets('agendada que no empezó y con cancelable en falso: ni botón '
          'ni texto', (tester) async {
        await _pump(
          tester,
          _entry(cancelable: false),
          now: _uy(8, 0),
          size: layout.size,
        );

        _expectNothingOffered();
      });

      testWidgets('ya empezó con el campo ausente: ni botón ni texto', (
        tester,
      ) async {
        await _pump(tester, _entry(), now: _uy(10, 30), size: layout.size);

        _expectNothingOffered();
      });

      testWidgets('ya empezó con cancelable en verdadero: ni botón ni texto', (
        tester,
      ) async {
        await _pump(
          tester,
          _entry(cancelable: true),
          now: _uy(10, 30),
          size: layout.size,
        );

        _expectNothingOffered();
      });

      testWidgets('ya empezó con cancelable en falso: ni botón ni texto', (
        tester,
      ) async {
        await _pump(
          tester,
          _entry(cancelable: false),
          now: _uy(10, 30),
          size: layout.size,
        );

        _expectNothingOffered();
      });

      testWidgets('justo en el instante de inicio no se ofrece Cancelar', (
        tester,
      ) async {
        await _pump(tester, _entry(), now: _uy(10, 0), size: layout.size);

        _expectNothingOffered();
      });

      testWidgets('un minuto antes del inicio sí se ofrece Cancelar', (
        tester,
      ) async {
        await _pump(tester, _entry(), now: _uy(9, 59), size: layout.size);

        _expectOffered();
      });

      for (final status in const {
        'ATENDIDA': 'Atendida',
        'NO_ATENDIDA': 'No atendida',
        'NO_ASISTIO': 'No asistió',
        'NO_SE_PRESENTO': 'No se presentó',
        'CANCELADA_SOCIO': 'Cancelada por el socio',
        'CANCELADA_INSTITUCION': 'Cancelada por la institución',
      }.entries) {
        testWidgets('${status.key} no muestra botón ni textos', (tester) async {
          for (final cancelable in const <bool?>[null, true, false]) {
            await _pump(
              tester,
              _entry(status: status.key, cancelable: cancelable),
              now: _uy(8, 0),
              size: layout.size,
            );

            _expectNothingOffered(status: status.value);
          }
        });
      }
    });
  }

  group('a 320 px con Roboto y texto al doble', () {
    testWidgets('con el botón Cancelar no desborda', (tester) async {
      await _pump(
        tester,
        _entry(),
        now: _uy(8, 0),
        size: const Size(320, 1800),
        textScale: 2,
      );

      _expectOffered();
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(_cancelButton);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    });

    testWidgets('sin botón la tarjeta no desborda y queda solo el estado', (
      tester,
    ) async {
      await _pump(
        tester,
        _entry(cancelable: false),
        now: _uy(8, 0),
        size: const Size(320, 1800),
        textScale: 2,
      );

      _expectNothingOffered();
      expect(tester.takeException(), isNull);
    });
  });
}
