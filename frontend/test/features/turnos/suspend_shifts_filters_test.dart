import 'dart:async';

import 'package:agenda_medica/core/fakes/fake_admin_database.dart';
import 'package:agenda_medica/core/fakes/fake_shift_database.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/turnos/models/new_weekly_shift.dart';
import 'package:agenda_medica/features/turnos/models/shift_number.dart';
import 'package:agenda_medica/features/turnos/models/suspension_filter.dart';
import 'package:agenda_medica/features/turnos/models/suspension_preview.dart';
import 'package:agenda_medica/features/turnos/models/suspension_result.dart';
import 'package:agenda_medica/features/turnos/providers/shift_repository_provider.dart';
import 'package:agenda_medica/features/turnos/providers/shift_suspension_repository_provider.dart';
import 'package:agenda_medica/features/turnos/providers/suspend_shifts_controller.dart';
import 'package:agenda_medica/features/turnos/providers/suspension_clock_provider.dart';
import 'package:agenda_medica/features/turnos/repositories/fake_shift_repository.dart';
import 'package:agenda_medica/features/turnos/repositories/shift_suspension_fake_repository.dart';
import 'package:agenda_medica/features/turnos/repositories/shift_suspension_repository.dart';
import 'package:agenda_medica/features/turnos/screens/shift_routes.dart';
import 'package:agenda_medica/features/turnos/screens/suspend_shifts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/load_roboto.dart';

/// "Hoy" de todos los tests: miercoles 04/11/2026.
final _today = DateTime.utc(2026, 11, 4);

const _rangeMessage =
    'La fecha "Desde" no puede ser posterior a la fecha "Hasta".';

/// Retiene la vista previa mientras [gate] no se complete.
class _GatedSuspension implements ShiftSuspensionRepository {
  _GatedSuspension(this._inner);

  final ShiftSuspensionRepository _inner;
  Completer<void>? gate;

  @override
  Future<SuspensionPreview> preview(List<int> ids) async {
    await gate?.future;
    return _inner.preview(ids);
  }

  @override
  Future<SuspensionResult> suspend({
    required SuspensionFilter filter,
    required List<int> ids,
    String? observation,
    required int confirmedCount,
  }) => _inner.suspend(
    filter: filter,
    ids: ids,
    observation: observation,
    confirmedCount: confirmedCount,
  );
}

class _Setup {
  _Setup() {
    admin = FakeAdminDatabase();
    db = FakeShiftDatabase(admin, seed: false);
    // Carla Méndez, Medicina General, los miércoles del 07/10 al 30/12/2026:
    // ids 1 a 13; el 7 es el 18/11.
    db.createWeeklyShift(
      NewWeeklyShift(
        doctorId: doctorId('Méndez'),
        specialtyId: specialtyId('Medicina General'),
        clinicId: admin.clinics[0].id,
        weekday: 3,
        startDate: DateTime.utc(2026, 10, 7),
        endDate: DateTime.utc(2026, 12, 30),
        numbers: [
          ShiftNumber(
            number: 1,
            startMinutes: ShiftNumber.parseTime('09:00'),
            endMinutes: ShiftNumber.parseTime('09:20'),
          ),
        ],
      ),
    );
    suspension = _GatedSuspension(
      FakeShiftSuspensionRepository(
        db,
        appointmentsByShift: const {7: 2},
        today: () => _today,
        latency: Duration.zero,
      ),
    );
  }

  late final FakeAdminDatabase admin;
  late final FakeShiftDatabase db;
  late final _GatedSuspension suspension;

  int doctorId(String lastName) => admin.accounts
      .firstWhere((a) => a.role == UserRole.medico && a.lastName == lastName)
      .id;

  int specialtyId(String name) =>
      admin.specialties.firstWhere((s) => s.name == name).id;
}

Future<_Setup> _pump(
  WidgetTester tester, {
  Size size = const Size(900, 1800),
  double textScale = 1,
}) async {
  final s = _Setup();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: kSuspendShiftsPath,
    routes: [
      GoRoute(
        path: kSuspendShiftsPath,
        builder: (_, _) => const SuspendShiftsScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        shiftRepositoryProvider.overrideWith(
          (ref) async => FakeShiftRepository(s.db, latency: Duration.zero),
        ),
        shiftSuspensionRepositoryProvider.overrideWith(
          (ref) async => s.suspension,
        ),
        suspensionClockProvider.overrideWithValue(() => _today),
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
  return s;
}

const _doctorKey = Key('suspend-doctor');
const _specialtyKey = Key('suspend-specialty');

Future<void> _choose(WidgetTester tester, Key key, String option) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// El `DropdownButton` del campo [key], sin atarse al tipo de su valor.
dynamic _dropdown(WidgetTester tester, Key key) => tester.widget(
  find.descendant(
    of: find.byKey(key),
    matching: find.byWidgetPredicate((w) => w is DropdownButton),
  ),
);

/// Lo que ofrece el desplegable [key], en orden.
List<String> _options(WidgetTester tester, Key key) => [
  for (final item in _dropdown(tester, key).items as List)
    ((item as DropdownMenuItem).child as Text).data!,
];

Object? _value(WidgetTester tester, Key key) => _dropdown(tester, key).value;

bool _enabled(WidgetTester tester, Key key) =>
    _dropdown(tester, key).onChanged != null;

Finder _hint(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.text('Elegí'));

Finder get _clear => find.byKey(const Key('clear-suspension-filters'));

Finder get _searchButton => find.byKey(const Key('suspend-search'));

Future<void> _enterDate(WidgetTester tester, String label, String text) async {
  await tester.enterText(find.widgetWithText(TextFormField, label), text);
  await tester.pump();
}

String _fieldText(WidgetTester tester, String label) => tester
    .widget<TextFormField>(find.widgetWithText(TextFormField, label))
    .controller!
    .text;

Future<void> _tapClear(WidgetTester tester) async {
  await tester.ensureVisible(_clear);
  await tester.tap(_clear);
  await tester.pumpAndSettle();
}

Future<void> _tapSearch(WidgetTester tester) async {
  await tester.ensureVisible(_searchButton);
  await tester.tap(_searchButton);
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(SuspendShiftsScreen)));

SuspendShiftsState _state(WidgetTester tester) =>
    _container(tester).read(suspendShiftsControllerProvider);

bool _clearEnabled(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(_clear).onPressed != null;

void main() {
  setUpAll(loadRoboto);

  group('sin selección', () {
    testWidgets('Médico ofrece los tres y Especialidad las tres de ellos, '
        'nada deshabilitado y con «Elegí» de ayuda', (tester) async {
      await _pump(tester);

      expect(_options(tester, _doctorKey), [
        'Florencia Acosta',
        'Carla Méndez',
        'Esteban Silva',
      ]);
      expect(_options(tester, _specialtyKey), [
        'Cardiología',
        'Dermatología',
        'Medicina General',
      ]);
      expect(_value(tester, _doctorKey), isNull);
      expect(_value(tester, _specialtyKey), isNull);
      expect(_enabled(tester, _doctorKey), isTrue);
      expect(_enabled(tester, _specialtyKey), isTrue);
      expect(_hint(_doctorKey), findsOneWidget);
      expect(_hint(_specialtyKey), findsOneWidget);
    });
  });

  group('elegir primero uno de los dos', () {
    testWidgets('con Florencia Acosta, Especialidad ofrece solo Dermatología '
        'y Medicina General, sin elegir ninguna', (tester) async {
      await _pump(tester);

      await _choose(tester, _doctorKey, 'Florencia Acosta');

      expect(_options(tester, _specialtyKey), [
        'Dermatología',
        'Medicina General',
      ]);
      expect(_value(tester, _specialtyKey), isNull);
      expect(_enabled(tester, _doctorKey), isTrue);
      expect(_enabled(tester, _specialtyKey), isTrue);
    });

    testWidgets('con Medicina General, Médico ofrece solo Florencia Acosta '
        'y Carla Méndez', (tester) async {
      await _pump(tester);

      await _choose(tester, _specialtyKey, 'Medicina General');

      expect(_options(tester, _doctorKey), [
        'Florencia Acosta',
        'Carla Méndez',
      ]);
      expect(_value(tester, _doctorKey), isNull);
      expect(_enabled(tester, _doctorKey), isTrue);
    });
  });

  group('selección automática y bloqueo', () {
    testWidgets('elegir a Carla Méndez elige sola Medicina General y deja '
        'Especialidad deshabilitada', (tester) async {
      final s = await _pump(tester);

      await _choose(tester, _doctorKey, 'Carla Méndez');

      expect(_value(tester, _specialtyKey), s.specialtyId('Medicina General'));
      expect(_enabled(tester, _specialtyKey), isFalse);
      expect(
        find.descendant(
          of: find.byKey(_specialtyKey),
          matching: find.text('Medicina General'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('elegir Cardiología elige solo a Esteban Silva y deja los '
        'dos deshabilitados', (tester) async {
      final s = await _pump(tester);

      await _choose(tester, _specialtyKey, 'Cardiología');

      expect(_value(tester, _doctorKey), s.doctorId('Silva'));
      expect(_value(tester, _specialtyKey), s.specialtyId('Cardiología'));
      expect(_enabled(tester, _doctorKey), isFalse);
      expect(_enabled(tester, _specialtyKey), isFalse);
    });
  });

  group('cambio sin avisos', () {
    testWidgets('de Medicina General a Dermatología con Florencia Acosta '
        'conserva el médico, sin avisos, y Médico queda deshabilitado', (
      tester,
    ) async {
      final s = await _pump(tester);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Medicina General');
      expect(_value(tester, _doctorKey), s.doctorId('Acosta'));

      await _choose(tester, _specialtyKey, 'Dermatología');

      expect(_value(tester, _doctorKey), s.doctorId('Acosta'));
      expect(_value(tester, _specialtyKey), s.specialtyId('Dermatología'));
      expect(_enabled(tester, _doctorKey), isFalse);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('Se quitó'), findsNothing);
    });
  });

  group('Limpiar', () {
    testWidgets('es un OutlinedButton con el ícono de filtro tachado', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(
        find.descendant(
          of: _clear,
          matching: find.byIcon(Icons.filter_alt_off_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _clear, matching: find.text('Limpiar')),
        findsOneWidget,
      );
    });

    testWidgets('vacía médico, especialidad y Hasta, devuelve Desde a hoy y '
        'quita los bloqueos', (tester) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _enterDate(tester, 'Desde', '01/10/2026');
      await _enterDate(tester, 'Hasta', '30/12/2026');
      expect(_enabled(tester, _specialtyKey), isFalse);

      await _tapClear(tester);

      expect(_value(tester, _doctorKey), isNull);
      expect(_value(tester, _specialtyKey), isNull);
      expect(_enabled(tester, _doctorKey), isTrue);
      expect(_enabled(tester, _specialtyKey), isTrue);
      expect(_hint(_doctorKey), findsOneWidget);
      expect(_hint(_specialtyKey), findsOneWidget);
      expect(_fieldText(tester, 'Hasta'), '');
      expect(_fieldText(tester, 'Desde'), '04/11/2026');
    });

    testWidgets('descarta la lista buscada, las casillas elegidas y la '
        'observación', (tester) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _enterDate(tester, 'Desde', '01/10/2026');
      await _enterDate(tester, 'Hasta', '30/12/2026');
      await _tapSearch(tester);
      await tester.tap(find.byKey(const Key('suspend-check-7')));
      await tester.pump();
      _container(tester)
          .read(suspendShiftsControllerProvider.notifier)
          .setObservation('aviso');
      expect(find.byType(CheckboxListTile), findsWidgets);
      expect(_state(tester).selectedIds, {7});

      await _tapClear(tester);

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(_state(tester).filter, isNull);
      expect(_state(tester).selectedIds, isEmpty);
      expect(_state(tester).observation, '');
    });

    testWidgets('está deshabilitado con la vista previa en curso', (
      tester,
    ) async {
      final s = await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _enterDate(tester, 'Desde', '01/10/2026');
      await _enterDate(tester, 'Hasta', '30/12/2026');
      await _tapSearch(tester);
      expect(_clearEnabled(tester), isTrue);
      await tester.tap(find.byKey(const Key('suspend-check-7')));
      await tester.pump();
      s.suspension.gate = Completer<void>();

      await tester.tap(find.byKey(const Key('preview-suspension')));
      await tester.pump();

      expect(_state(tester).phase, SuspendPhase.previewing);
      expect(_clearEnabled(tester), isFalse);
      s.suspension.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('después de limpiar se puede buscar con otros valores', (
      tester,
    ) async {
      final s = await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _enterDate(tester, 'Hasta', '30/12/2026');
      await _tapSearch(tester);
      await _tapClear(tester);

      await _choose(tester, _specialtyKey, 'Cardiología');
      await _enterDate(tester, 'Hasta', '31/12/2026');
      await _tapSearch(tester);

      final filter = _state(tester).filter!;
      expect(filter.doctorId, s.doctorId('Silva'));
      expect(filter.specialtyId, s.specialtyId('Cardiología'));
      expect(filter.fromDate, DateTime.utc(2026, 11, 4));
      expect(filter.toDate, DateTime.utc(2026, 12, 31));
    });

    testWidgets('el error de rango se ve en Hasta y Limpiar lo borra', (
      tester,
    ) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _enterDate(tester, 'Desde', '10/12/2026');
      await _enterDate(tester, 'Hasta', '01/12/2026');
      await _tapSearch(tester);
      expect(find.text(_rangeMessage), findsOneWidget);

      await _tapClear(tester);

      expect(find.text(_rangeMessage), findsNothing);
    });
  });

  group('Buscar', () {
    testWidgets('usa los ids que se ven, también el elegido solo', (
      tester,
    ) async {
      final s = await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _enterDate(tester, 'Desde', '01/10/2026');
      await _enterDate(tester, 'Hasta', '30/12/2026');

      await _tapSearch(tester);

      final filter = _state(tester).filter!;
      expect(filter.doctorId, s.doctorId('Méndez'));
      expect(filter.specialtyId, s.specialtyId('Medicina General'));
      expect(find.byKey(const Key('suspend-check-7')), findsOneWidget);
    });
  });

  group('a 320 px con Roboto y texto al doble', () {
    testWidgets('el formulario con Limpiar, también con un desplegable '
        'deshabilitado, no desborda', (tester) async {
      await _pump(tester, size: const Size(320, 1800), textScale: 2);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Dermatología');
      expect(_enabled(tester, _doctorKey), isFalse);

      expect(tester.takeException(), isNull);
      for (final finder in [
        find.byKey(_doctorKey),
        find.byKey(_specialtyKey),
        _clear,
        _searchButton,
      ]) {
        await tester.ensureVisible(finder);
        final rect = tester.getRect(finder);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
      }
    });
  });
}
