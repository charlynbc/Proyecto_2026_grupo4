import 'package:agenda_medica/core/fakes/fake_admin_database.dart';
import 'package:agenda_medica/core/fakes/fake_shift_database.dart';
import 'package:agenda_medica/core/utils/ui_date.dart';
import 'package:agenda_medica/core/utils/uruguay_time.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/especialidades/providers/specialty_repository_provider.dart';
import 'package:agenda_medica/features/especialidades/repositories/fake_specialty_repository.dart';
import 'package:agenda_medica/features/turnos/models/doctor.dart';
import 'package:agenda_medica/features/turnos/models/new_weekly_shift.dart';
import 'package:agenda_medica/features/turnos/models/shift_filters.dart';
import 'package:agenda_medica/features/turnos/models/shift_page.dart';
import 'package:agenda_medica/features/turnos/models/weekly_shift.dart';
import 'package:agenda_medica/features/turnos/providers/reinstatement_repository_provider.dart';
import 'package:agenda_medica/features/turnos/providers/shift_repository_provider.dart';
import 'package:agenda_medica/features/turnos/repositories/fake_shift_repository.dart';
import 'package:agenda_medica/features/turnos/repositories/shift_reinstatement_repository.dart';
import 'package:agenda_medica/features/turnos/repositories/shift_repository.dart';
import 'package:agenda_medica/features/turnos/screens/reinstate_shifts_screen.dart';
import 'package:agenda_medica/features/turnos/screens/shift_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/load_roboto.dart';

const _specialtyRemoved =
    'Se quitó la especialidad elegida porque ese médico no la atiende.';
const _doctorRemoved =
    'Se quitó el médico elegido porque no atiende esa especialidad.';
const _missingFields =
    'Elegí el médico, la especialidad y las dos fechas, y volvé a buscar.';

DateTime get _today => UruguayTime.today();
DateTime get _inTwoWeeks => _today.add(const Duration(days: 14));

/// Anota los pedidos de la lista de turnos y delega todo en el Fake.
class _Recording implements ShiftRepository {
  _Recording(this._inner);

  final ShiftRepository _inner;
  final List<ShiftFilters> calls = [];

  @override
  Future<ShiftPage> listShifts(ShiftFilters filters) {
    calls.add(filters);
    return _inner.listShifts(filters);
  }

  @override
  Future<List<Doctor>> listDoctors({int? specialtyId}) =>
      _inner.listDoctors(specialtyId: specialtyId);

  @override
  Future<WeeklyShift> createWeeklyShift(NewWeeklyShift data) =>
      _inner.createWeeklyShift(data);

  @override
  Future<WeeklyShift> getWeeklyShift(int id) => _inner.getWeeklyShift(id);
}

class _NoReinstatement implements ShiftReinstatementRepository {
  @override
  Future<ShiftReinstatementResult> reinstate(
    ShiftReinstatement request,
  ) async => throw UnimplementedError('Estos tests no rehabilitan');
}

class _Harness {
  const _Harness(this.repository, this.admin);

  final _Recording repository;
  final FakeAdminDatabase admin;

  int doctorId(String lastName) => admin.accounts
      .firstWhere((a) => a.role == UserRole.medico && a.lastName == lastName)
      .id;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  Size size = const Size(900, 1800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final admin = FakeAdminDatabase();
  final db = FakeShiftDatabase(admin, seed: false);
  final repository = _Recording(
    FakeShiftRepository(db, latency: Duration.zero),
  );
  final router = GoRouter(
    initialLocation: kReinstateShiftsPath,
    routes: [
      GoRoute(
        path: kReinstateShiftsPath,
        builder: (_, _) => const ReinstateShiftsScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        shiftRepositoryProvider.overrideWith((ref) async => repository),
        specialtyRepositoryProvider.overrideWith(
          (ref) async => FakeSpecialtyRepository(admin, latency: Duration.zero),
        ),
        reinstatementRepositoryProvider.overrideWith(
          (ref) async => _NoReinstatement(),
        ),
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
  return _Harness(repository, admin);
}

const _doctorKey = Key('reinstate-doctor');
const _specialtyKey = Key('reinstate-specialty');

Future<void> _choose(WidgetTester tester, Key key, String option) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Lo que ofrece el desplegable [key], en orden.
List<String> _options(WidgetTester tester, Key key) {
  final dropdown = tester.widget<DropdownButton<int?>>(
    find.descendant(
      of: find.byKey(key),
      matching: find.byType(DropdownButton<int?>),
    ),
  );
  return [for (final item in dropdown.items!) (item.child as Text).data!];
}

/// El valor que tiene el desplegable [key].
int? _value(WidgetTester tester, Key key) => tester
    .widget<DropdownButton<int?>>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(DropdownButton<int?>),
      ),
    )
    .value;

Future<void> _typeDates(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextField, 'Desde'),
    formatUiDate(_today),
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'Hasta'),
    formatUiDate(_inTwoWeeks),
  );
  await tester.pump();
}

String _fieldText(WidgetTester tester, String label) => tester
    .widget<TextField>(find.widgetWithText(TextField, label))
    .controller!
    .text;

void main() {
  setUpAll(loadRoboto);

  group('sin ninguna selección', () {
    testWidgets('cada desplegable ofrece todo su catálogo', (tester) async {
      await _pump(tester);

      expect(_options(tester, _doctorKey), [
        'Elegí',
        'Florencia Acosta',
        'Carla Méndez',
        'Esteban Silva',
      ]);
      expect(_options(tester, _specialtyKey), [
        'Elegí',
        'Cardiología',
        'Dermatología',
        'Medicina General',
      ]);
    });
  });

  group('elegir primero el médico', () {
    testWidgets('Especialidad ofrece solo las de Florencia Acosta', (
      tester,
    ) async {
      await _pump(tester);

      await _choose(tester, _doctorKey, 'Florencia Acosta');

      expect(_options(tester, _specialtyKey), [
        'Elegí',
        'Dermatología',
        'Medicina General',
      ]);
    });

    testWidgets('Especialidad ofrece solo la de Carla Méndez', (tester) async {
      await _pump(tester);

      await _choose(tester, _doctorKey, 'Carla Méndez');

      expect(_options(tester, _specialtyKey), ['Elegí', 'Medicina General']);
    });
  });

  group('elegir primero la especialidad', () {
    testWidgets('Médico ofrece solo quien atiende Cardiología', (tester) async {
      await _pump(tester);

      await _choose(tester, _specialtyKey, 'Cardiología');

      expect(_options(tester, _doctorKey), ['Elegí', 'Esteban Silva']);
    });

    testWidgets('Médico ofrece solo quienes atienden Medicina General', (
      tester,
    ) async {
      await _pump(tester);

      await _choose(tester, _specialtyKey, 'Medicina General');

      expect(_options(tester, _doctorKey), [
        'Elegí',
        'Florencia Acosta',
        'Carla Méndez',
      ]);
    });
  });

  group('gana lo último que se eligió', () {
    testWidgets('al cambiar a un médico que no tiene esa especialidad se '
        'quita solo la especialidad, con aviso, y las fechas siguen', (
      tester,
    ) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _choose(tester, _specialtyKey, 'Medicina General');
      await _typeDates(tester);

      await _choose(tester, _doctorKey, 'Esteban Silva');

      expect(find.text(_specialtyRemoved), findsOneWidget);
      expect(_value(tester, _specialtyKey), isNull);
      expect(_options(tester, _specialtyKey), ['Elegí', 'Cardiología']);
      expect(_fieldText(tester, 'Desde'), formatUiDate(_today));
      expect(_fieldText(tester, 'Hasta'), formatUiDate(_inTwoWeeks));
    });

    testWidgets('al cambiar a una especialidad que el médico no tiene se '
        'quita solo el médico, con aviso, y las fechas siguen', (tester) async {
      await _pump(tester);
      await _choose(tester, _specialtyKey, 'Cardiología');
      await _choose(tester, _doctorKey, 'Esteban Silva');
      await _typeDates(tester);

      await _choose(tester, _specialtyKey, 'Medicina General');

      expect(find.text(_doctorRemoved), findsOneWidget);
      expect(_value(tester, _doctorKey), isNull);
      expect(_options(tester, _doctorKey), [
        'Elegí',
        'Florencia Acosta',
        'Carla Méndez',
      ]);
      expect(_fieldText(tester, 'Desde'), formatUiDate(_today));
      expect(_fieldText(tester, 'Hasta'), formatUiDate(_inTwoWeeks));
    });

    testWidgets('al cambiar a una opción compatible no se quita nada ni se '
        'avisa', (tester) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Medicina General');

      await _choose(tester, _doctorKey, 'Carla Méndez');

      expect(find.text(_specialtyRemoved), findsNothing);
      expect(find.text(_doctorRemoved), findsNothing);
      expect(_value(tester, _specialtyKey), isNotNull);
      expect(_options(tester, _specialtyKey), ['Elegí', 'Medicina General']);
    });
  });

  group('Buscar usa lo que se ve en pantalla', () {
    testWidgets('pide con los ids de los dos desplegables', (tester) async {
      final harness = await _pump(tester);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Dermatología');
      await _typeDates(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await tester.pumpAndSettle();

      expect(harness.repository.calls, hasLength(1));
      final call = harness.repository.calls.single;
      expect(call.doctorId, harness.doctorId('Acosta'));
      expect(call.doctorId, _value(tester, _doctorKey));
      expect(call.specialtyId, 3);
      expect(call.specialtyId, _value(tester, _specialtyKey));
    });

    testWidgets('tras quitar la especialidad no busca y pide completar', (
      tester,
    ) async {
      final harness = await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _choose(tester, _specialtyKey, 'Medicina General');
      await _typeDates(tester);
      await _choose(tester, _doctorKey, 'Esteban Silva');

      await tester.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await tester.pumpAndSettle();

      expect(harness.repository.calls, isEmpty);
      expect(find.text(_missingFields), findsOneWidget);
    });

    testWidgets('con una combinación elegida a mano busca con esos ids', (
      tester,
    ) async {
      final harness = await _pump(tester);
      await _choose(tester, _specialtyKey, 'Medicina General');
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _typeDates(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await tester.pumpAndSettle();

      final call = harness.repository.calls.single;
      expect(call.doctorId, harness.doctorId('Méndez'));
      expect(call.specialtyId, 1);
    });
  });

  group('a 320 px con Roboto y texto al doble', () {
    testWidgets('los desplegables y el aviso no desbordan', (tester) async {
      await _pump(tester, size: const Size(320, 1800), textScale: 2);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Medicina General');

      await _choose(tester, _doctorKey, 'Esteban Silva');

      expect(find.text(_specialtyRemoved), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final key in [_doctorKey, _specialtyKey]) {
        final rect = tester.getRect(find.byKey(key));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
      }
    });
  });
}
