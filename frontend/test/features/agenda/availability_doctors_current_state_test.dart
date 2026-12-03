import 'dart:async';

import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/network/api_exception.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/core/theme/app_theme.dart';
import 'package:agenda_medica/features/agenda/models/appointment.dart';
import 'package:agenda_medica/features/agenda/models/availability_query.dart';
import 'package:agenda_medica/features/agenda/models/available_number.dart';
import 'package:agenda_medica/features/agenda/models/doctor_with_specialties.dart';
import 'package:agenda_medica/features/agenda/models/referral.dart';
import 'package:agenda_medica/features/agenda/providers/agenda_repository_provider.dart';
import 'package:agenda_medica/features/agenda/repositories/agenda_repository.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/cuenta/providers/account_repository_provider.dart';
import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:agenda_medica/features/especialidades/providers/specialties_provider.dart';
import 'package:agenda_medica/features/novedades/providers/announcements_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/app_lifecycle.dart';
import '../../helpers/load_roboto.dart';
import '../cuenta/account_test_support.dart' show RecordingAccountRepository;

const _path = '/socio/disponibilidad';
const _otherSection = '/socio/inicio';
const _doctorsFailure = 'Fallo controlado al pedir los médicos.';
const _latency = Duration(milliseconds: 50);

const _general = Specialty(
  id: 1,
  name: 'Medicina general',
  requiresReferral: false,
);
const _cardio = Specialty(id: 2, name: 'Cardiología', requiresReferral: true);

const _ana = DoctorWithSpecialties(
  id: 4,
  firstName: 'Ana',
  lastName: 'Pérez',
  specialties: [
    SpecialtyRef(id: 1, name: 'Medicina general'),
    SpecialtyRef(id: 2, name: 'Cardiología'),
  ],
);
const _beto = DoctorWithSpecialties(
  id: 5,
  firstName: 'Beto',
  lastName: 'Díaz',
  specialties: [SpecialtyRef(id: 1, name: 'Medicina general')],
);
const _carla = DoctorWithSpecialties(
  id: 6,
  firstName: 'Carla',
  lastName: 'Gómez',
  specialties: [SpecialtyRef(id: 2, name: 'Cardiología')],
);

/// Repositorio con memoria y 50 ms de latencia por pedido. Los médicos son los
/// de [doctors], que el test cambia para simular altas y bajas de otro
/// administrador. La disponibilidad siempre viene vacía: acá no se prueba.
class _Agenda implements AgendaRepository {
  List<DoctorWithSpecialties> doctors = [_ana, _beto];
  int doctorCalls = 0;
  bool doctorsFailing = false;
  Completer<void>? doctorsGate;
  final queries = <AvailabilityQuery>[];

  void release() {
    final pending = doctorsGate;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  Future<List<DoctorWithSpecialties>> listDoctors({int? specialtyId}) async {
    doctorCalls++;
    await Future<void>.delayed(_latency);
    await doctorsGate?.future;
    if (doctorsFailing) throw const ApiException(_doctorsFailure);
    return List.of(doctors);
  }

  @override
  Future<List<AvailableNumber>> listAvailability(AvailabilityQuery q) async {
    queries.add(q);
    await Future<void>.delayed(_latency);
    return const [];
  }

  @override
  Future<List<Referral>> listReferrals() async => const [];

  @override
  Future<Appointment> book({required int numberId, int? referralId}) async =>
      throw UnsupportedError('Estos tests no agendan');
}

class _SocioSession extends SessionNotifier {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.authenticated,
    accessToken: 'medicos-estado-actual',
    role: UserRole.socio,
  );
}

class _Harness {
  const _Harness(this.container, this.router, this.agenda);

  final ProviderContainer container;
  final GoRouter router;
  final _Agenda agenda;
}

/// Deja pasar un segundo de a cuadros. No usa `pumpAndSettle`: con un pedido
/// frenado y el indicador a la vista no terminaría.
Future<void> _advance(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// El router real con su shell, en «Reservar consulta» y sin buscar. Con
/// [settle] en `false` solo avanza un cuadro: el test del bucle mide el
/// tiempo por su cuenta.
Future<_Harness> _pump(
  WidgetTester tester, {
  Size size = const Size(900, 1800),
  double textScale = 1,
  bool settle = true,
  bool doctorsFailFirst = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final agenda = _Agenda()..doctorsFailing = doctorsFailFirst;
  final container = ProviderContainer(
    overrides: [
      useFakesProvider.overrideWithValue(true),
      sessionProvider.overrideWith(_SocioSession.new),
      agendaRepositoryProvider.overrideWith((ref) async => agenda),
      specialtiesProvider.overrideWith((ref) async => [_general, _cardio]),
      latestAnnouncementsProvider.overrideWith((ref) async => []),
      accountRepositoryProvider.overrideWith(
        (ref) async => RecordingAccountRepository(),
      ),
    ],
  );
  final router = container.read(goRouterProvider)..go(_path);
  addTearDown(() async {
    agenda.release();
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: appTheme,
        locale: const Locale('es', 'UY'),
        supportedLocales: const [Locale('es', 'UY')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  if (settle) {
    await _advance(tester);
  } else {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return _Harness(container, router, agenda);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _advance(tester);
  await tester.tap(finder);
  await _advance(tester);
}

Future<void> _selectSpecialty(WidgetTester tester, String name) async {
  await _tap(tester, find.byKey(const Key('filter-specialty')));
  await tester.tap(find.text(name).last);
  await _advance(tester);
}

Future<void> _selectDoctor(WidgetTester tester, String label) async {
  await _tap(tester, find.byKey(const Key('filter-doctor')));
  await tester.tap(find.text(label).last);
  await _advance(tester);
}

Future<void> _leaveAndReturn(WidgetTester tester, _Harness harness) async {
  harness.router.go(_otherSection);
  await _advance(tester);
  harness.router.go(_path);
  await _advance(tester);
}

/// Lo que muestra el selector «Médico» ahora mismo.
Finder _inDoctor(String text) => find.descendant(
  of: find.byKey(const Key('filter-doctor')),
  matching: find.text(text),
);

Finder _inSpecialty(String text) => find.descendant(
  of: find.byKey(const Key('filter-specialty')),
  matching: find.text(text),
);

final _loadingDoctors = find.text('Cargando médicos');
final _retry = find.widgetWithText(OutlinedButton, 'Reintentar');
const _help =
    'Elegí una especialidad o un médico y tocá Buscar para ver '
    'los números disponibles.';

/// Los ids de médico que ofrece el selector (sin «Todos»).
List<int?> _doctorOptions(WidgetTester tester) {
  final field = tester.widget<DropdownButton<int?>>(
    find.descendant(
      of: find.byKey(const Key('filter-doctor')),
      matching: find.byType(DropdownButton<int?>),
    ),
  );
  return [
    for (final item in field.items!)
      if (item.value != null) item.value,
  ];
}

bool _doctorEnabled(WidgetTester tester) {
  final field = tester.widget<DropdownButtonFormField<int?>>(
    find.byKey(const Key('filter-doctor')),
  );
  return field.onChanged != null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRoboto);

  testWidgets('con el shell real el listado de médicos no entra en un bucle '
      'de pedidos', (tester) async {
    // Cada pedido tarda 50 ms de reloj falso: si algo vuelve a pedir en
    // bucle, el tiempo avanza y el test cuenta en vez de colgarse.
    final harness = await _pump(tester, settle: false);

    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (harness.agenda.doctorCalls > 500) break;
    }

    // 10 segundos de reloj falso y un solo pedido, el de la carga inicial.
    expect(harness.agenda.doctorCalls, 1);
    expect(find.byKey(const Key('filter-doctor')), findsOneWidget);
  });

  testWidgets('al volver desde otra sección aparece el médico nuevo', (
    tester,
  ) async {
    final harness = await _pump(tester);
    expect(harness.agenda.doctorCalls, 1);

    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctors = [_ana, _beto, _carla];
    harness.router.go(_path);
    await _advance(tester);

    expect(harness.agenda.doctorCalls, 2);
    await _tap(tester, find.byKey(const Key('filter-doctor')));
    expect(find.text('Gómez, Carla'), findsWidgets);
  });

  testWidgets('al volver hace un pedido y conserva la lista mientras llega', (
    tester,
  ) async {
    final harness = await _pump(tester);
    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctors = [_ana, _beto, _carla];
    final gate = harness.agenda.doctorsGate = Completer<void>();

    harness.router.go(_path);
    await _advance(tester);

    // La carga inicial y el único pedido al volver.
    expect(harness.agenda.doctorCalls, 2);
    // La lista anterior sigue usable y no aparece el aviso de carga.
    expect(_loadingDoctors, findsNothing);
    expect(_doctorEnabled(tester), isTrue);
    expect(_doctorOptions(tester), [4, 5]);

    gate.complete();
    await _advance(tester);
    expect(harness.agenda.doctorCalls, 2);
    expect(_doctorOptions(tester), [4, 5, 6]);
  });

  testWidgets('al volver del segundo plano pide una vez y muestra lo nuevo', (
    tester,
  ) async {
    final harness = await _pump(tester);
    harness.agenda.doctors = [_ana, _beto, _carla];

    backgroundAndReturn(tester);
    await _advance(tester);

    expect(harness.agenda.doctorCalls, 2);
    await _tap(tester, find.byKey(const Key('filter-doctor')));
    expect(find.text('Gómez, Carla'), findsWidgets);
  });

  testWidgets('si falla al volver ofrece Reintentar y este muestra la carga', (
    tester,
  ) async {
    final harness = await _pump(tester);
    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctorsFailing = true;
    harness.router.go(_path);
    await _advance(tester);

    expect(harness.agenda.doctorCalls, 2);
    expect(find.text(_doctorsFailure), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(_loadingDoctors, findsNothing);

    harness.agenda.doctorsFailing = false;
    final gate = harness.agenda.doctorsGate = Completer<void>();
    await tester.ensureVisible(_retry);
    await tester.tap(_retry);
    await tester.pump(const Duration(milliseconds: 100));

    expect(harness.agenda.doctorCalls, 3);
    expect(_loadingDoctors, findsOneWidget);
    expect(find.text(_doctorsFailure), findsNothing);
    expect(_retry, findsNothing);

    gate.complete();
    await _advance(tester);
    expect(_loadingDoctors, findsNothing);
    expect(find.text(_doctorsFailure), findsNothing);
  });

  testWidgets('si falla la carga inicial el aviso aparece enseguida y con un '
      'solo pedido', (tester) async {
    final harness = await _pump(tester, doctorsFailFirst: true);

    expect(harness.agenda.doctorCalls, 1);
    expect(find.text(_doctorsFailure), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(_loadingDoctors, findsNothing);
    expect(_doctorEnabled(tester), isFalse);

    harness.agenda.doctorsFailing = false;
    await tester.ensureVisible(_retry);
    await tester.tap(_retry);
    await _advance(tester);
    expect(harness.agenda.doctorCalls, 2);
    expect(find.text(_doctorsFailure), findsNothing);
    expect(_doctorEnabled(tester), isTrue);
  });

  testWidgets('el médico elegido desaparece: se limpia solo esa selección y '
      'quedan la especialidad y las fechas', (tester) async {
    final harness = await _pump(tester);
    await _selectSpecialty(tester, 'Medicina general');
    await _selectDoctor(tester, 'Díaz, Beto');
    await tester.enterText(find.byType(TextField).at(0), '01/12/2026');
    await tester.enterText(find.byType(TextField).at(1), '10/12/2026');
    await _advance(tester);
    expect(_inDoctor('Díaz, Beto'), findsOneWidget);

    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctors = [_ana];
    harness.router.go(_path);
    await _advance(tester);

    expect(harness.agenda.doctorCalls, 2);
    // El médico vuelve a «Todos»; lo demás se conserva.
    expect(_inDoctor('Díaz, Beto'), findsNothing);
    expect(_inDoctor('Todos'), findsOneWidget);
    expect(_inSpecialty('Medicina general'), findsOneWidget);
    expect(find.text('01/12/2026'), findsOneWidget);
    expect(find.text('10/12/2026'), findsOneWidget);
  });

  testWidgets('si desaparece el único filtro vuelve la ayuda', (tester) async {
    final harness = await _pump(tester);
    await _selectDoctor(tester, 'Díaz, Beto');
    await _tap(tester, find.byKey(const Key('availability-search-button')));
    expect(harness.agenda.queries.single.doctorId, 5);
    expect(find.text(_help), findsNothing);

    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctors = [_ana];
    harness.router.go(_path);
    await _advance(tester);

    expect(_inDoctor('Todos'), findsOneWidget);
    expect(find.text(_help), findsOneWidget);
  });

  testWidgets('si el médico elegido sigue en el listado no se toca', (
    tester,
  ) async {
    final harness = await _pump(tester);
    await _selectDoctor(tester, 'Díaz, Beto');

    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctors = [_ana, _beto, _carla];
    harness.router.go(_path);
    await _advance(tester);

    expect(harness.agenda.doctorCalls, 2);
    expect(_inDoctor('Díaz, Beto'), findsOneWidget);
  });

  testWidgets('al volver conserva especialidad, médico, fechas y sentido', (
    tester,
  ) async {
    final harness = await _pump(tester);
    await _selectSpecialty(tester, 'Medicina general');
    await _selectDoctor(tester, 'Díaz, Beto');
    await tester.enterText(find.byType(TextField).at(0), '01/12/2026');
    await tester.enterText(find.byType(TextField).at(1), '10/12/2026');
    await _tap(tester, find.byKey(const Key('filter-direction')));
    await _tap(tester, find.byKey(const Key('availability-search-button')));

    await _leaveAndReturn(tester, harness);

    expect(harness.agenda.doctorCalls, 2);
    expect(_inSpecialty('Medicina general'), findsOneWidget);
    expect(_inDoctor('Díaz, Beto'), findsOneWidget);
    expect(find.text('01/12/2026'), findsOneWidget);
    expect(find.text('10/12/2026'), findsOneWidget);
    expect(find.text('Descendente'), findsOneWidget);
  });

  testWidgets('a 320 px con texto al doble el aviso y Reintentar se ven '
      'dentro del ancho', (tester) async {
    final harness = await _pump(
      tester,
      size: const Size(320, 1800),
      textScale: 2,
    );
    harness.router.go(_otherSection);
    await _advance(tester);
    harness.agenda.doctorsFailing = true;
    harness.router.go(_path);
    await _advance(tester);

    final message = find.text(_doctorsFailure);
    expect(message, findsOneWidget);
    expect(MediaQuery.textScalerOf(tester.element(message)).scale(10), 20);
    await tester.ensureVisible(_retry);
    final rect = tester.getRect(_retry);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });
}
