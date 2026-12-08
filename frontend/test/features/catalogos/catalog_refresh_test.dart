// Los catálogos de especialidades y consultorios se vuelven a pedir al volver,
// no pasan de una cuenta a la otra y las pantallas de corrección piden sus
// propios datos. App real (`MyApp`) con repositorios falsos que cuentan los
// pedidos.
import 'dart:async';

import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/fakes/fake_admin_database.dart';
import 'package:agenda_medica/core/network/api_exception.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/consultorios/models/clinic.dart';
import 'package:agenda_medica/features/consultorios/providers/clinic_repository_provider.dart';
import 'package:agenda_medica/features/consultorios/providers/clinics_provider.dart';
import 'package:agenda_medica/features/consultorios/repositories/fake_clinic_repository.dart';
import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:agenda_medica/features/especialidades/providers/specialties_provider.dart';
import 'package:agenda_medica/features/especialidades/providers/specialty_repository_provider.dart';
import 'package:agenda_medica/features/especialidades/repositories/fake_specialty_repository.dart';
import 'package:agenda_medica/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_lifecycle.dart';

/// Pedidos hechos a cada catálogo y fallas que se les pueden inyectar.
class _Requests {
  int specialties = 0;
  int clinics = 0;
  int specialtyFailures = 0;
  bool failClinics = false;

  /// Igual que [clinicsGate], para las especialidades.
  Completer<void>? specialtiesGate;

  /// Si no es `null`, los consultorios no responden hasta que se completa.
  Completer<void>? clinicsGate;
}

class _Specialties extends FakeSpecialtyRepository {
  _Specialties(super.db, this.requests) : super(latency: Duration.zero);

  final _Requests requests;

  @override
  Future<List<Specialty>> list() async {
    requests.specialties++;
    await requests.specialtiesGate?.future;
    if (requests.specialtyFailures > 0) {
      requests.specialtyFailures--;
      throw const ApiException();
    }
    return super.list();
  }
}

class _Clinics extends FakeClinicRepository {
  _Clinics(super.db, this.requests) : super(latency: Duration.zero);

  final _Requests requests;

  @override
  Future<List<Clinic>> list() async {
    requests.clinics++;
    await requests.clinicsGate?.future;
    if (requests.failClinics) throw const ApiException();
    return super.list();
  }
}

class _Session extends SessionNotifier {
  _Session(this.role);

  final UserRole role;

  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    role: role,
    accessToken: 'primera-cuenta',
  );
}

class _App {
  _App(this.tester, this.container, this.requests);

  final WidgetTester tester;
  final ProviderContainer container;
  final _Requests requests;

  FakeAdminDatabase get db => container.read(fakeAdminDatabaseProvider);

  /// Deja correr los pedidos (sin latencia) y las transiciones.
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> go(String location) async {
    container.read(goRouterProvider).go(location);
    await settle();
  }

  Future<void> logout() async {
    container.read(sessionProvider.notifier).clear();
    await settle();
  }

  Future<void> login(UserRole role) async {
    container
        .read(sessionProvider.notifier)
        .setAuthenticated(accessToken: 'segunda-cuenta', role: role);
    await settle();
  }

  Future<void> returnFromBackground() async {
    backgroundAndReturn(tester);
    await settle();
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await settle();
  }

  Future<void> pick(String key, String option) async {
    await tap(find.byKey(Key(key)));
    await tester.tap(find.text(option).last);
    await settle();
  }
}

Future<_App> _start(
  WidgetTester tester,
  UserRole role, {
  _Requests? requests,
}) async {
  final counters = requests ?? _Requests();
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        useFakesProvider.overrideWithValue(true),
        sessionProvider.overrideWith(() => _Session(role)),
        specialtyRepositoryProvider.overrideWith(
          (ref) async =>
              _Specialties(ref.watch(fakeAdminDatabaseProvider), counters),
        ),
        clinicRepositoryProvider.overrideWith(
          (ref) async =>
              _Clinics(ref.watch(fakeAdminDatabaseProvider), counters),
        ),
      ],
      child: const MyApp(),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MyApp)),
  );
  final app = _App(tester, container, counters);
  await app.settle();
  return app;
}

/// Los textos de las opciones del desplegable que está en [key] (o que es
/// [key]).
List<String> _options(WidgetTester tester, String key) {
  final dropdown = tester.widget(
    find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byWidgetPredicate((w) => w is DropdownButton),
      matchRoot: true,
    ),
  ) as DropdownButton;
  return [for (final item in dropdown.items!) (item.child as Text).data!];
}

Object? _selected(WidgetTester tester, String key) => (tester.widget(
  find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byWidgetPredicate((w) => w is DropdownButton),
    matchRoot: true,
  ),
) as DropdownButton).value;

/// Los textos de los campos del formulario de corrección, en orden.
List<String> _fields(WidgetTester tester) => [
  for (final field in tester.widgetList<TextFormField>(
    find.byType(TextFormField),
  ))
    field.controller!.text,
];

void _addSpecialty(_App app, String name, {bool requiresReferral = false}) {
  app.db.specialties.add(
    Specialty(
      id: app.db.newSpecialtyId(),
      name: name,
      requiresReferral: requiresReferral,
    ),
  );
}

void _replaceSpecialty(
  _App app,
  int id, {
  required String name,
  required bool requiresReferral,
}) {
  final index = app.db.specialties.indexWhere((s) => s.id == id);
  app.db.specialties[index] = Specialty(
    id: id,
    name: name,
    requiresReferral: requiresReferral,
  );
}

void _replaceClinic(
  _App app,
  int id, {
  required String name,
  required String location,
}) {
  final index = app.db.clinics.indexWhere((c) => c.id == id);
  app.db.clinics[index] = Clinic(id: id, name: name, location: location);
}

/// Los nombres que devuelve el catálogo compartido sin abrir una pantalla. Un
/// error guardado vuelve como texto, para que falle la comparación.
Future<List<String>> _storedSpecialties(_App app) async {
  final names = app.container
      .read(specialtiesProvider.future)
      .then(
        (items) => [for (final s in items) s.name],
        onError: (Object error) => ['error: ${error.runtimeType}'],
      );
  await app.settle();
  return names;
}

/// Cuántos desplegables en pantalla ofrecen "Cardiología".
int _dropdownsWithCardiology(WidgetTester tester) => find
    .byWidgetPredicate(
      (widget) =>
          widget is DropdownButton &&
          (widget.items ?? const []).any((item) {
            final child = item.child;
            return child is Text && child.data == 'Cardiología';
          }),
    )
    .evaluate()
    .length;

/// Recarga el catálogo de especialidades y comprueba con [check] la pantalla
/// mientras la respuesta no llegó.
Future<void> _whileSpecialtiesRefresh(_App app, void Function() check) async {
  final gate = Completer<void>();
  app.requests.specialtiesGate = gate;
  app.container.invalidate(specialtiesProvider);
  await app.tester.pump();
  await app.tester.pump(const Duration(milliseconds: 100));
  check();
  app.requests.specialtiesGate = null;
  gate.complete();
  await app.settle();
}

/// Recarga el catálogo de especialidades y hace que la recarga falle.
Future<void> _failSpecialtiesRefresh(_App app) async {
  app.requests.specialtyFailures = 1;
  app.container.invalidate(specialtiesProvider);
  await app.settle();
}

const _newShift = '/funcionario/turnos/nuevo';
const _shifts = '/funcionario/turnos';
const _result = '/medico/consultas/15/resultado';

void main() {
  group('cambio de cuenta', () {
    testWidgets('1a. el catálogo guardado no pasa a la cuenta siguiente', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go(_newShift);
      _addSpecialty(app, 'Nefrología');

      await app.logout();
      await app.login(UserRole.funcionario);

      expect(await _storedSpecialties(app), [
        'Cardiología',
        'Dermatología',
        'Medicina General',
        'Nefrología',
      ]);
    });

    testWidgets('1b. el desplegable de la cuenta siguiente trae el alta', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go(_newShift);
      _addSpecialty(app, 'Nefrología');

      await app.logout();
      await app.login(UserRole.funcionario);
      await app.go(_newShift);

      expect(_options(tester, 'field-specialty'), [
        'Cardiología',
        'Dermatología',
        'Medicina General',
        'Nefrología',
      ]);
    });

    testWidgets('7. un error de una cuenta no pasa a la otra', (tester) async {
      final app = await _start(
        tester,
        UserRole.funcionario,
        requests: _Requests()..specialtyFailures = 1,
      );
      await app.go(_shifts);
      expect(app.requests.specialties, 1);

      await app.logout();
      await app.login(UserRole.funcionario);

      expect(await _storedSpecialties(app), [
        'Cardiología',
        'Dermatología',
        'Medicina General',
      ]);
      expect(app.requests.specialties, 2);
    });

    testWidgets('resguardo: cerrar sesión no pide los catálogos', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go(_newShift);

      final specialties = app.requests.specialties;
      final clinics = app.requests.clinics;

      await app.logout();

      expect(app.requests.specialties, specialties);
      expect(app.requests.clinics, clinics);
    });
  });

  group('al volver', () {
    testWidgets('2. el filtro de Turnos ofrece el alta hecha por fuera', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go(_shifts);
      await app.go('/funcionario/agendas');
      _addSpecialty(app, 'Nefrología');

      await app.go(_shifts);

      expect(_options(tester, 'filter-specialty'), [
        'Todas',
        'Cardiología',
        'Dermatología',
        'Medicina General',
        'Nefrología',
      ]);
    });

    testWidgets('3. reabrir Nuevo turno trae el consultorio nuevo', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go(_newShift);
      await app.go(_shifts);
      app.db.clinics.add(
        Clinic(
          id: app.db.newClinicId(),
          name: 'Consultorio 1',
          location: 'Piso 3',
        ),
      );

      await app.go(_newShift);

      expect(_options(tester, 'field-clinic'), [
        'Consultorio 1',
        'Consultorio 3',
        'Consultorio 7',
        'Consultorio 12',
      ]);
    });

    testWidgets('8. Nuevo turno vuelve a pedir y conserva lo elegido', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go(_newShift);
      await app.pick('field-specialty', 'Cardiología');
      await app.pick('field-clinic', 'Consultorio 7');
      final specialties = app.requests.specialties;
      final clinics = app.requests.clinics;

      await app.returnFromBackground();

      expect(_selected(tester, 'field-specialty'), 2);
      expect(_selected(tester, 'field-clinic'), 2);
      expect(app.requests.specialties, specialties + 1);
      expect(app.requests.clinics, clinics + 1);
    });

    testWidgets('9. el resultado del médico pide una sola vez y ofrece las '
        'que requieren pase', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.go(_result);
      final specialties = app.requests.specialties;

      await app.returnFromBackground();

      expect(app.requests.specialties, specialties + 1);
      expect(_options(tester, 'referral-specialty'), [
        'Cardiología',
        'Dermatología',
      ]);
    });

    testWidgets('resguardo: la especialidad elegida para el pase deja de '
        'requerirlo', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.go(_result);
      await app.pick('referral-specialty', 'Cardiología');
      _replaceSpecialty(app, 2, name: 'Cardiología', requiresReferral: false);

      await app.returnFromBackground();

      expect(tester.takeException(), isNull);
    });

    testWidgets('resguardo: un refresco que falla conserva los consultorios '
        'del diálogo', (tester) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go('/funcionario/turnos/configuracion/1');
      await app.tap(find.byKey(const Key('weekly-shift-change-clinic')));
      app.requests.failClinics = true;

      await app.returnFromBackground();

      expect(_options(tester, 'weekly-shift-clinic-select'), [
        'Consultorio 3',
        'Consultorio 7',
        'Consultorio 12',
      ]);
    });
  });

  group('corregir', () {
    testWidgets('4. la especialidad se abre con el nombre actual', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/especialidades/1/corregir');
      await app.go('/admin/especialidades');
      _replaceSpecialty(
        app,
        1,
        name: 'Clínica Médica',
        requiresReferral: false,
      );

      await app.go('/admin/especialidades/1/corregir');

      expect(_fields(tester), ['Clínica Médica']);
    });

    testWidgets('5. el consultorio se abre con los datos actuales', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/consultorios/2/corregir');
      await app.go('/admin/consultorios');
      _replaceClinic(app, 2, name: 'Consultorio 8', location: 'Piso 4');

      await app.go('/admin/consultorios/2/corregir');

      expect(_fields(tester), ['Consultorio 8', 'Piso 4']);
    });

    testWidgets('6. se puede corregir una especialidad creada por fuera', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/especialidades/1/corregir');
      await app.go('/admin/especialidades');
      _addSpecialty(app, 'Nefrología');

      await app.go('/admin/especialidades/4/corregir');

      expect(find.text('No encontramos esa especialidad.'), findsNothing);
      expect(_fields(tester), ['Nefrología']);
    });

    testWidgets('resguardo: volver del segundo plano no pisa lo escrito', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/especialidades/1/corregir');
      await tester.enterText(find.byType(TextFormField), 'Pediatría');

      await app.returnFromBackground();

      expect(_fields(tester), ['Pediatría']);
      expect(app.requests.specialties, 1);
    });

    testWidgets('extra a: guardar la ubicación no pisa el nombre cambiado '
        'por fuera', (tester) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/consultorios/2/corregir');
      _replaceClinic(app, 2, name: 'Consultorio 8', location: 'Piso 1');
      await app.returnFromBackground();

      await tester.enterText(find.byType(TextFormField).last, 'Piso 9');
      await tester.pump();
      await app.tap(find.byKey(const Key('edit-clinic-save')));

      final saved = app.db.clinics.singleWhere((c) => c.id == 2);
      expect((saved.name, saved.location), ('Consultorio 8', 'Piso 9'));
    });

    testWidgets('extra b: tampoco si el catálogo se recarga con la pantalla '
        'abierta', (tester) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/consultorios/2/corregir');
      _replaceClinic(app, 2, name: 'Consultorio 8', location: 'Piso 1');
      app.container.invalidate(clinicsProvider);
      await app.settle();

      await tester.enterText(find.byType(TextFormField).last, 'Piso 9');
      await tester.pump();
      await app.tap(find.byKey(const Key('edit-clinic-save')));

      final saved = app.db.clinics.singleWhere((c) => c.id == 2);
      expect((saved.name, saved.location), ('Consultorio 8', 'Piso 9'));
    });
  });

  group('con datos cargados, un refresco no los saca de la pantalla', () {
    for (final (name, role, location, tab) in const [
      ('Disponibilidad', UserRole.socio, '/socio/disponibilidad', null),
      ('Atenciones', UserRole.medico, '/medico/atenciones', null),
      ('Resultado de la consulta', UserRole.medico, _result, null),
      ('Nuevo turno', UserRole.funcionario, _newShift, null),
      (
        'Estadísticas de pases',
        UserRole.administrador,
        '/admin/estadisticas',
        'stats-tab-referrals',
      ),
      (
        'Estadísticas de franjas',
        UserRole.administrador,
        '/admin/estadisticas',
        'stats-tab-time-slots',
      ),
    ]) {
      testWidgets('$name conserva las especialidades al recargar', (
        tester,
      ) async {
        final app = await _start(tester, role);
        await app.go(location);
        if (tab != null) await app.tap(find.byKey(Key(tab)));
        final before = _dropdownsWithCardiology(tester);
        expect(before, greaterThan(0));

        await _whileSpecialtiesRefresh(
          app,
          () => expect(_dropdownsWithCardiology(tester), before),
        );
        await _failSpecialtiesRefresh(app);

        expect(_dropdownsWithCardiology(tester), before);
        expect(find.text('Reintentar'), findsNothing);
      });
    }

    // Su filtro ofrece las especialidades del historial del socio, así que se
    // mira el desplegable por su clave.
    testWidgets('Mis consultas conserva el filtro al recargar', (tester) async {
      final app = await _start(tester, UserRole.socio);
      await app.go('/socio/consultas');
      const filter = Key('history-filter-specialty');
      expect(find.byKey(filter), findsOneWidget);

      await _whileSpecialtiesRefresh(
        app,
        () => expect(find.byKey(filter), findsOneWidget),
      );
      await _failSpecialtiesRefresh(app);

      expect(find.byKey(filter), findsOneWidget);
      expect(
        find.textContaining('No se pudieron cargar las especialidades'),
        findsNothing,
      );
    });

    testWidgets('el alta de médico conserva las especialidades al '
        'recargar', (tester) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/usuarios/nuevo');
      await app.tap(find.byType(DropdownButtonFormField<UserRole>));
      await tester.tap(find.text('Médico').last);
      await app.settle();
      expect(
        find.widgetWithText(CheckboxListTile, 'Cardiología'),
        findsOneWidget,
      );

      await _whileSpecialtiesRefresh(
        app,
        () => expect(
          find.widgetWithText(CheckboxListTile, 'Cardiología'),
          findsOneWidget,
        ),
      );
      await _failSpecialtiesRefresh(app);

      expect(
        find.widgetWithText(CheckboxListTile, 'Cardiología'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('el diálogo no muestra el giro mientras se recargan los '
        'consultorios', (tester) async {
      final app = await _start(tester, UserRole.funcionario);
      await app.go('/funcionario/turnos/configuracion/1');
      await app.tap(find.byKey(const Key('weekly-shift-change-clinic')));
      final gate = Completer<void>();
      app.requests.clinicsGate = gate;

      app.container.invalidate(clinicsProvider);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byKey(const Key('weekly-shift-clinic-select')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      gate.complete();
      await app.settle();
    });
  });
}
