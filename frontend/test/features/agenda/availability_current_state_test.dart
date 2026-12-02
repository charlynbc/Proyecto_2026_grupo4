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
import 'package:agenda_medica/features/agenda/providers/availability_provider.dart';
import 'package:agenda_medica/features/agenda/providers/available_referrals_provider.dart';
import 'package:agenda_medica/features/agenda/repositories/agenda_repository.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/consultorios/models/clinic.dart';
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
const _failure = 'Fallo controlado al pedir la disponibilidad.';
const _referralsFailure = 'Fallo controlado al pedir los pases.';
const _takenMessage = 'El número ya no está disponible para agendar';
const _latency = Duration(milliseconds: 50);

const _general = Specialty(
  id: 1,
  name: 'Medicina general',
  requiresReferral: false,
);
const _cardio = Specialty(id: 2, name: 'Cardiología', requiresReferral: true);
const _clinic = Clinic(id: 1, name: 'Consultorio 1', location: 'Piso 2');

AvailableNumber _number(int id, Specialty specialty) => AvailableNumber(
  numberId: id,
  shiftId: 7,
  number: id,
  date: DateTime.utc(2026, 12, 5),
  startMinutes: 9 * 60 + 30,
  endMinutes: 9 * 60 + 45,
  doctor: const DoctorRef(id: 4, firstName: 'Ana', lastName: 'Pérez'),
  specialty: specialty,
  clinic: _clinic,
);

Referral _referral(int id, DateTime expiresOn) => Referral(
  id: id,
  specialty: _cardio,
  issuedAt: DateTime.utc(2026, 11, 1, 12),
  expiresOn: expiresOn,
);

/// Repositorio con memoria y 50 ms de latencia. Los números 11 y 12 son de
/// Medicina general y el 21 de Cardiología; [taken] son los que tomó otro.
class _Agenda implements AgendaRepository {
  final queries = <AvailabilityQuery>[];
  final taken = <int>{};
  List<Referral> referrals = [_referral(31, DateTime.utc(2026, 12, 20))];
  int referralCalls = 0;
  bool failing = false;
  bool referralsFailing = false;
  Completer<void>? gate;
  Completer<void>? referralsGate;

  int get calls => queries.length;

  void release() {
    for (final pending in [gate, referralsGate]) {
      if (pending != null && !pending.isCompleted) pending.complete();
    }
  }

  @override
  Future<List<AvailableNumber>> listAvailability(AvailabilityQuery q) async {
    queries.add(q);
    await Future<void>.delayed(_latency);
    await gate?.future;
    if (failing) throw const ApiException(_failure);
    return [
      for (final number in [
        _number(11, _general),
        _number(12, _general),
        _number(21, _cardio),
      ])
        if (!taken.contains(number.numberId) &&
            (q.specialtyId == null || number.specialty.id == q.specialtyId))
          number,
    ];
  }

  @override
  Future<List<Referral>> listReferrals() async {
    referralCalls++;
    await Future<void>.delayed(_latency);
    await referralsGate?.future;
    if (referralsFailing) throw const ApiException(_referralsFailure);
    return List.of(referrals);
  }

  @override
  Future<List<DoctorWithSpecialties>> listDoctors({int? specialtyId}) async =>
      const [
        DoctorWithSpecialties(
          id: 4,
          firstName: 'Ana',
          lastName: 'Pérez',
          specialties: [
            SpecialtyRef(id: 1, name: 'Medicina general'),
            SpecialtyRef(id: 2, name: 'Cardiología'),
          ],
        ),
      ];

  /// Los números que se pidió agendar.
  final booked = <int>[];

  /// Solo rechaza: estos tests no llegan a agendar.
  @override
  Future<Appointment> book({required int numberId, int? referralId}) async {
    booked.add(numberId);
    await Future<void>.delayed(_latency);
    if (taken.contains(numberId)) {
      throw const BookingException(
        BookingFailure.numberUnavailable,
        _takenMessage,
      );
    }
    throw UnsupportedError('Estos tests no agendan');
  }
}

class _SocioSession extends SessionNotifier {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.authenticated,
    accessToken: 'disponibilidad-estado-actual',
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
/// frenado y el indicador de carga a la vista no terminaría.
Future<void> _advance(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Un minuto: alcanza para agotar los reintentos automáticos de Riverpod.
Future<void> _waitOneMinute(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

/// El router real con su shell, en "Reservar consulta" y sin buscar.
Future<_Harness> _pump(
  WidgetTester tester, {
  Size size = const Size(900, 1800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final agenda = _Agenda();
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
  await _advance(tester);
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

Future<void> _tapSearch(WidgetTester tester) =>
    _tap(tester, find.byKey(const Key('availability-search-button')));

Future<void> _search(
  WidgetTester tester, [
  String name = 'Medicina general',
]) async {
  await _selectSpecialty(tester, name);
  await _tapSearch(tester);
}

Future<void> _leaveAndReturn(WidgetTester tester, _Harness harness) async {
  harness.router.go(_otherSection);
  await _advance(tester);
  harness.router.go(_path);
  await _advance(tester);
}

Finder _row(int id) => find.byKey(Key('number-$id'));
final _spinner = find.byType(CircularProgressIndicator);
final _retry = find.widgetWithText(OutlinedButton, 'Reintentar');

/// El texto del diálogo para un pase que vence el [date].
Finder _referralUntil(String date) =>
    find.textContaining('vigente hasta $date');
final _noReferral = find.textContaining('No encontramos un pase');

bool _canBook(WidgetTester tester, int id) =>
    tester.widget<FilledButton>(find.byKey(Key('book-$id'))).onPressed != null;

bool _canConfirm(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('confirm-booking')))
        .onPressed !=
    null;

/// Busca Cardiología y abre la confirmación del número 21.
Future<void> _openCardioDialog(WidgetTester tester) async {
  await _search(tester, 'Cardiología');
  await _tap(tester, find.byKey(const Key('book-21')));
  expect(_referralUntil('20/12/2026'), findsOneWidget);
}

void main() {
  setUpAll(loadRoboto);

  group('a) al volver se ve el dato nuevo', () {
    for (final (name, comeBack) in [
      ('desde otra sección', _leaveAndReturn),
      (
        'del segundo plano',
        (WidgetTester tester, _Harness harness) async {
          backgroundAndReturn(tester);
          await _advance(tester);
        },
      ),
    ]) {
      testWidgets('$name: pide una vez y conserva la lista mientras llega', (
        tester,
      ) async {
        final harness = await _pump(tester);
        await _search(tester);
        expect(harness.agenda.calls, 1);
        expect(_row(11), findsOneWidget);

        harness.agenda.taken.add(11);
        final gate = harness.agenda.gate = Completer<void>();
        await comeBack(tester, harness);

        expect(harness.agenda.calls, 2);
        expect(_row(11), findsOneWidget);
        expect(_spinner, findsNothing);
        // Agendar sigue habilitado: si ya lo tomaron, lo dice el servidor.
        expect(_canBook(tester, 12), isTrue);

        gate.complete();
        await _advance(tester);
        expect(_row(11), findsNothing);
        expect(_row(12), findsOneWidget);
        expect(harness.agenda.calls, 2);
      });
    }
  });

  testWidgets('b) al volver se piden los mismos filtros y fechas, que siguen '
      'puestos', (tester) async {
    final harness = await _pump(tester);
    await _selectSpecialty(tester, 'Medicina general');
    final dates = find.byType(TextField);
    await tester.enterText(dates.at(0), '01/12/2026');
    await tester.enterText(dates.at(1), '10/12/2026');
    await _tapSearch(tester);
    await _tap(tester, find.byKey(const Key('filter-direction')));
    expect(harness.agenda.calls, 2);

    await _leaveAndReturn(tester, harness);

    expect(harness.agenda.calls, 3);
    final query = harness.agenda.queries.last;
    expect(query.specialtyId, 1);
    expect(query.doctorId, isNull);
    expect(query.from, DateTime.utc(2026, 12, 1));
    expect(query.to, DateTime.utc(2026, 12, 10));
    expect(query.direction, SortDirection.desc);
    expect(find.text('01/12/2026'), findsOneWidget);
    expect(find.text('10/12/2026'), findsOneWidget);
    expect(find.text('Medicina general'), findsWidgets);
    expect(find.text('Descendente'), findsOneWidget);
  });

  group('c) un filtro nuevo no deja a la vista la lista anterior', () {
    testWidgets('al buscar otra especialidad', (tester) async {
      final harness = await _pump(tester);
      await _search(tester);

      final gate = harness.agenda.gate = Completer<void>();
      await _search(tester, 'Cardiología');

      expect(_spinner, findsOneWidget);
      expect(_row(11), findsNothing);
      expect(_row(12), findsNothing);
      gate.complete();
      await _advance(tester);
      expect(_row(21), findsOneWidget);
    });

    testWidgets('al buscar con otra fecha', (tester) async {
      final harness = await _pump(tester);
      await _search(tester);

      final gate = harness.agenda.gate = Completer<void>();
      await tester.enterText(find.byType(TextField).at(0), '01/12/2026');
      await _tapSearch(tester);

      expect(_spinner, findsOneWidget);
      expect(_row(11), findsNothing);
      gate.complete();
      await _advance(tester);
    });
  });

  testWidgets('d) el aviso de error aparece enseguida', (tester) async {
    final harness = await _pump(tester);
    harness.agenda.failing = true;
    await _search(tester);

    expect(find.text(_failure), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(harness.agenda.calls, 1);
    await _waitOneMinute(tester);
  });

  testWidgets('d) Reintentar tras un error con dato previo muestra la carga', (
    tester,
  ) async {
    final harness = await _pump(tester);
    await _search(tester);
    harness.agenda.failing = true;
    harness.container.invalidate(availabilityProvider);
    await _waitOneMinute(tester);
    expect(find.text(_failure), findsOneWidget);

    harness.agenda.failing = false;
    final gate = harness.agenda.gate = Completer<void>();
    final before = harness.agenda.calls;
    await _tap(tester, _retry);

    expect(harness.agenda.calls, before + 1);
    expect(_spinner, findsOneWidget);
    expect(find.text(_failure), findsNothing);
    expect(_row(11), findsNothing);
    gate.complete();
    await _advance(tester);
    expect(_row(11), findsOneWidget);
  });

  testWidgets('e) con la pantalla abierta los pedidos quedan acotados', (
    tester,
  ) async {
    final harness = await _pump(tester);
    await _search(tester);
    await _advance(tester);
    await _advance(tester);
    await _advance(tester);
    expect(harness.agenda.calls, 1);

    backgroundAndReturn(tester);
    await _advance(tester);
    await _advance(tester);
    await _advance(tester);
    expect(harness.agenda.calls, 2);
  });

  group('f) pases en la confirmación', () {
    testWidgets('al volver del segundo plano pide una vez, conserva el pase y '
        'muestra el nuevo', (tester) async {
      final harness = await _pump(tester);
      await _openCardioDialog(tester);
      expect(harness.agenda.referralCalls, 1);

      harness.agenda.referrals = [_referral(32, DateTime.utc(2026, 12, 30))];
      final gate = harness.agenda.referralsGate = Completer<void>();
      backgroundAndReturn(tester);
      await _advance(tester);

      expect(harness.agenda.referralCalls, 2);
      expect(_referralUntil('20/12/2026'), findsOneWidget);
      expect(_noReferral, findsNothing);
      expect(_canConfirm(tester), isFalse);

      gate.complete();
      await _advance(tester);
      expect(_referralUntil('30/12/2026'), findsOneWidget);
      expect(_canConfirm(tester), isTrue);
      expect(harness.agenda.referralCalls, 2);
    });

    testWidgets('Reintentar tras un error con dato previo muestra la carga', (
      tester,
    ) async {
      final harness = await _pump(tester);
      await _openCardioDialog(tester);
      harness.agenda.referralsFailing = true;
      harness.container.invalidate(availableReferralsProvider);
      await _advance(tester);
      expect(find.text(_referralsFailure), findsOneWidget);

      harness.agenda.referralsFailing = false;
      final gate = harness.agenda.referralsGate = Completer<void>();
      await _tap(tester, find.widgetWithText(TextButton, 'Reintentar'));

      expect(harness.agenda.referralCalls, 3);
      expect(_spinner, findsOneWidget);
      expect(find.text(_referralsFailure), findsNothing);
      expect(_canConfirm(tester), isFalse);
      gate.complete();
      await _advance(tester);
      expect(_referralUntil('20/12/2026'), findsOneWidget);
    });
  });

  testWidgets('h) si falla el pedido al volver, el aviso reemplaza la lista', (
    tester,
  ) async {
    final harness = await _pump(tester);
    await _search(tester);

    harness.agenda.failing = true;
    backgroundAndReturn(tester);
    await _advance(tester);

    expect(harness.agenda.calls, 2);
    expect(find.text(_failure), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(_row(11), findsNothing);
    expect(_row(12), findsNothing);
  });

  testWidgets('i) si falla el pedido de pases con el diálogo abierto, muestra '
      'el error y no deja confirmar', (tester) async {
    final harness = await _pump(tester);
    await _openCardioDialog(tester);

    harness.agenda.referralsFailing = true;
    backgroundAndReturn(tester);
    await _advance(tester);

    expect(harness.agenda.referralCalls, 2);
    expect(find.text(_referralsFailure), findsOneWidget);
    expect(_referralUntil('20/12/2026'), findsNothing);
    expect(_noReferral, findsNothing);
    expect(_canConfirm(tester), isFalse);
  });

  testWidgets('j) si el número desaparece con el diálogo abierto, sigue '
      'abierto y al confirmar se ve el mensaje del servidor', (tester) async {
    final harness = await _pump(tester);
    await _search(tester);
    await _tap(tester, find.byKey(const Key('book-11')));

    harness.agenda.taken.add(11);
    backgroundAndReturn(tester);
    await _advance(tester);

    expect(harness.agenda.calls, 2);
    expect(_row(11), findsNothing);
    expect(find.text('Confirmar consulta'), findsOneWidget);
    expect(_canConfirm(tester), isTrue);

    await _tap(tester, find.byKey(const Key('confirm-booking')));

    expect(harness.agenda.booked, [11]);
    expect(find.text(_takenMessage), findsOneWidget);
    expect(find.text('Confirmar consulta'), findsNothing);
    expect(_row(12), findsOneWidget);
  });

  group('k) una recarga no deja a la vista el dato anterior', () {
    testWidgets('en la lista', (tester) async {
      final harness = await _pump(tester);
      await _search(tester);

      harness.agenda.gate = Completer<void>();
      harness.container.invalidate(agendaRepositoryProvider);
      await _advance(tester);

      expect(_spinner, findsOneWidget);
      expect(_row(11), findsNothing);
    });

    testWidgets('en el diálogo de pases', (tester) async {
      final harness = await _pump(tester);
      await _openCardioDialog(tester);

      harness.agenda.gate = Completer<void>();
      harness.agenda.referralsGate = Completer<void>();
      harness.container.invalidate(agendaRepositoryProvider);
      await _advance(tester);

      expect(_referralUntil('20/12/2026'), findsNothing);
      expect(_noReferral, findsNothing);
      expect(_canConfirm(tester), isFalse);
    });
  });

  testWidgets('g) a 320 px con texto al doble el aviso de error no desborda', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      size: const Size(320, 900),
      textScale: 2,
    );
    harness.agenda.failing = true;
    await _search(tester);
    await _waitOneMinute(tester);

    final message = find.text(_failure);
    expect(message, findsOneWidget);
    expect(MediaQuery.textScalerOf(tester.element(message)).scale(10), 20);
    await tester.ensureVisible(_retry);
    await _advance(tester);
    final rect = tester.getRect(_retry);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });
}
