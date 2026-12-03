import 'package:agenda_medica/core/fakes/fake_admin_database.dart';
import 'package:agenda_medica/core/fakes/fake_shift_database.dart';
import 'package:agenda_medica/core/utils/ui_date.dart';
import 'package:agenda_medica/core/utils/uruguay_time.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/especialidades/models/specialty.dart';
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

const _missingFields =
    'Elegí el médico, la especialidad y las dos fechas, y volvé a buscar.';
const _emptySearch =
    'No hay turnos suspendidos en ese rango. Probá con otras fechas.';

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
  // Una especialidad que ningún médico atiende: no se tiene que ofrecer.
  admin.specialties.add(
    Specialty(
      id: admin.newSpecialtyId(),
      name: 'Traumatología',
      requiresReferral: true,
    ),
  );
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

DropdownButton<int?> _dropdown(WidgetTester tester, Key key) =>
    tester.widget<DropdownButton<int?>>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(DropdownButton<int?>),
      ),
    );

/// Lo que ofrece el desplegable [key], en orden (sin «Elegí», que es ayuda).
List<String> _options(WidgetTester tester, Key key) => [
  for (final item in _dropdown(tester, key).items!) (item.child as Text).data!,
];

/// El valor que tiene el desplegable [key].
int? _value(WidgetTester tester, Key key) => _dropdown(tester, key).value;

bool _enabled(WidgetTester tester, Key key) =>
    _dropdown(tester, key).onChanged != null;

/// «Elegí» a la vista en el desplegable: es el texto de ayuda.
Finder _hint(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.text('Elegí'));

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

Finder get _clear => find.widgetWithText(OutlinedButton, 'Limpiar');

Finder get _search => find.widgetWithText(FilledButton, 'Buscar');

void main() {
  setUpAll(loadRoboto);

  group('sin selección', () {
    testWidgets('Médico ofrece todos y Especialidad solo las que algún médico '
        'atiende, sin opción nula y con «Elegí» de ayuda', (tester) async {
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
      expect(_hint(_doctorKey), findsOneWidget);
      expect(_hint(_specialtyKey), findsOneWidget);
      expect(_enabled(tester, _doctorKey), isTrue);
      expect(_enabled(tester, _specialtyKey), isTrue);
    });
  });

  group('elegir primero el médico', () {
    testWidgets('Florencia Acosta: Especialidad ofrece solo Dermatología y '
        'Medicina General y no se selecciona nada solo', (tester) async {
      await _pump(tester);

      await _choose(tester, _doctorKey, 'Florencia Acosta');

      expect(_options(tester, _specialtyKey), [
        'Dermatología',
        'Medicina General',
      ]);
      expect(_value(tester, _specialtyKey), isNull);
      expect(_hint(_specialtyKey), findsOneWidget);
      expect(_enabled(tester, _specialtyKey), isTrue);
      expect(_enabled(tester, _doctorKey), isTrue);
    });

    testWidgets('Carla Méndez, con una sola especialidad: Medicina General '
        'se selecciona sola y Especialidad queda deshabilitada', (
      tester,
    ) async {
      await _pump(tester);

      await _choose(tester, _doctorKey, 'Carla Méndez');

      expect(_value(tester, _specialtyKey), 1);
      expect(_enabled(tester, _specialtyKey), isFalse);
      expect(
        find.descendant(
          of: find.byKey(_specialtyKey),
          matching: find.text('Medicina General'),
        ),
        findsOneWidget,
      );
    });
  });

  group('elegir primero la especialidad', () {
    testWidgets('Medicina General: Médico ofrece solo Florencia Acosta y '
        'Carla Méndez', (tester) async {
      await _pump(tester);

      await _choose(tester, _specialtyKey, 'Medicina General');

      expect(_options(tester, _doctorKey), [
        'Florencia Acosta',
        'Carla Méndez',
      ]);
      expect(_value(tester, _doctorKey), isNull);
      expect(_enabled(tester, _doctorKey), isTrue);
    });

    testWidgets('Cardiología: Esteban Silva se selecciona solo y Médico '
        'queda deshabilitado', (tester) async {
      final harness = await _pump(tester);

      await _choose(tester, _specialtyKey, 'Cardiología');

      expect(_value(tester, _doctorKey), harness.doctorId('Silva'));
      expect(_enabled(tester, _doctorKey), isFalse);
      expect(
        find.descendant(
          of: find.byKey(_doctorKey),
          matching: find.text('Esteban Silva'),
        ),
        findsOneWidget,
      );
    });
  });

  group('cambiar una elección ya filtrada', () {
    testWidgets('con Florencia Acosta y Dermatología, pasar a Medicina '
        'General sigue siendo válido, sin avisos, y el médico se conserva', (
      tester,
    ) async {
      final harness = await _pump(tester);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Dermatología');
      expect(_enabled(tester, _doctorKey), isFalse);

      await _choose(tester, _specialtyKey, 'Medicina General');

      expect(find.byType(SnackBar), findsNothing);
      expect(_value(tester, _doctorKey), harness.doctorId('Acosta'));
      expect(_value(tester, _specialtyKey), 1);
      expect(_enabled(tester, _doctorKey), isTrue);
      expect(_options(tester, _doctorKey), [
        'Florencia Acosta',
        'Carla Méndez',
      ]);
    });

    testWidgets('no hay más textos de limpieza automática', (tester) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Medicina General');
      await _choose(tester, _doctorKey, 'Carla Méndez');

      expect(
        find.text(
          'Se quitó la especialidad elegida porque ese médico no la atiende.',
        ),
        findsNothing,
      );
      expect(
        find.text(
          'Se quitó el médico elegido porque no atiende esa especialidad.',
        ),
        findsNothing,
      );
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('Limpiar', () {
    testWidgets('tiene el ícono de filtros apagados, como el de Agendas', (
      tester,
    ) async {
      await _pump(tester);

      expect(_clear, findsOneWidget);
      expect(find.byIcon(Icons.filter_alt_off_outlined), findsOneWidget);
    });

    testWidgets('deja todo vacío, sin bloqueos ni resultados anteriores', (
      tester,
    ) async {
      await _pump(tester);
      await _choose(tester, _specialtyKey, 'Cardiología');
      await _typeDates(tester);
      await tester.tap(_search);
      await tester.pumpAndSettle();
      expect(find.text(_emptySearch), findsOneWidget);
      expect(_enabled(tester, _doctorKey), isFalse);

      await tester.ensureVisible(_clear);
      await tester.tap(_clear);
      await tester.pumpAndSettle();

      expect(_value(tester, _doctorKey), isNull);
      expect(_value(tester, _specialtyKey), isNull);
      expect(_enabled(tester, _doctorKey), isTrue);
      expect(_enabled(tester, _specialtyKey), isTrue);
      expect(_fieldText(tester, 'Desde'), isEmpty);
      expect(_fieldText(tester, 'Hasta'), isEmpty);
      expect(find.text(_emptySearch), findsNothing);
      expect(find.text(_missingFields), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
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
    });

    testWidgets('después de limpiar se puede volver a elegir cualquier '
        'cosa', (tester) async {
      await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await tester.ensureVisible(_clear);
      await tester.tap(_clear);
      await tester.pumpAndSettle();

      await _choose(tester, _doctorKey, 'Florencia Acosta');

      expect(_value(tester, _specialtyKey), isNull);
      expect(_options(tester, _specialtyKey), [
        'Dermatología',
        'Medicina General',
      ]);
    });
  });

  group('Buscar usa lo que se ve en pantalla', () {
    testWidgets('pide con los ids elegidos', (tester) async {
      final harness = await _pump(tester);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Dermatología');
      await _typeDates(tester);

      await tester.tap(_search);
      await tester.pumpAndSettle();

      final call = harness.repository.calls.single;
      expect(call.doctorId, harness.doctorId('Acosta'));
      expect(call.doctorId, _value(tester, _doctorKey));
      expect(call.specialtyId, 3);
    });

    testWidgets('pide con el médico que se seleccionó solo', (tester) async {
      final harness = await _pump(tester);
      await _choose(tester, _specialtyKey, 'Cardiología');
      await _typeDates(tester);

      await tester.tap(_search);
      await tester.pumpAndSettle();

      final call = harness.repository.calls.single;
      expect(call.doctorId, harness.doctorId('Silva'));
      expect(call.specialtyId, 2);
    });

    testWidgets('pide con la especialidad que se seleccionó sola', (
      tester,
    ) async {
      final harness = await _pump(tester);
      await _choose(tester, _doctorKey, 'Carla Méndez');
      await _typeDates(tester);

      await tester.tap(_search);
      await tester.pumpAndSettle();

      final call = harness.repository.calls.single;
      expect(call.doctorId, harness.doctorId('Méndez'));
      expect(call.specialtyId, 1);
    });

    testWidgets('sin médico no busca y pide completar', (tester) async {
      final harness = await _pump(tester);
      await _choose(tester, _specialtyKey, 'Medicina General');
      await _typeDates(tester);

      await tester.tap(_search);
      await tester.pumpAndSettle();

      expect(harness.repository.calls, isEmpty);
      expect(find.text(_missingFields), findsOneWidget);
    });
  });

  group('a 320 px con Roboto y texto al doble', () {
    testWidgets('los desplegables, también uno deshabilitado, no desbordan', (
      tester,
    ) async {
      await _pump(tester, size: const Size(320, 1800), textScale: 2);
      await _choose(tester, _doctorKey, 'Florencia Acosta');
      await _choose(tester, _specialtyKey, 'Dermatología');
      expect(_enabled(tester, _doctorKey), isFalse);

      expect(tester.takeException(), isNull);
      for (final key in [_doctorKey, _specialtyKey]) {
        final rect = tester.getRect(find.byKey(key));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
      }
      await tester.ensureVisible(_clear);
      expect(tester.getRect(_clear).right, lessThanOrEqualTo(320));
    });
  });
}
