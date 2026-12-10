// Qué dirección ve el navegador al abrir una pantalla encima de otra con
// `push`. Cada caso toca el botón real y lee lo que la app le informa al
// navegador; Atrás y Adelante se simulan devolviéndole esas entradas.
import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/fakes/fake_database.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/features/agenda/models/appointment.dart';
import 'package:agenda_medica/features/agenda/models/appointment_history_page.dart';
import 'package:agenda_medica/features/agenda/models/appointment_history_query.dart';
import 'package:agenda_medica/features/agenda/providers/appointment_history_provider.dart';
import 'package:agenda_medica/features/agenda/repositories/fake_appointment_history_repository.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/auth/repositories/fake_auth_repository.dart';
import 'package:agenda_medica/features/historia_clinica/models/medical_history_entry.dart';
import 'package:agenda_medica/features/historia_clinica/models/medical_history_query.dart';
import 'package:agenda_medica/features/historia_clinica/providers/medical_history_repository_provider.dart';
import 'package:agenda_medica/features/historia_clinica/repositories/fake_medical_history_repository.dart';
import 'package:agenda_medica/features/medico/models/doctor_attention.dart';
import 'package:agenda_medica/features/medico/models/doctor_attention_query.dart';
import 'package:agenda_medica/features/medico/models/doctor_shift.dart';
import 'package:agenda_medica/features/medico/providers/doctor_agenda_controller.dart';
import 'package:agenda_medica/features/medico/providers/doctor_attention_repository_provider.dart';
import 'package:agenda_medica/features/medico/repositories/fake_doctor_attention_repository.dart';
import 'package:agenda_medica/features/medico/repositories/fake_doctor_shift_repository.dart';
import 'package:agenda_medica/features/medico/screens/doctor_appointment_result_screen.dart';
import 'package:agenda_medica/features/medico/screens/doctor_patient_history_screen.dart';
import 'package:agenda_medica/features/notificaciones/models/app_notification.dart';
import 'package:agenda_medica/features/notificaciones/providers/notification_list_provider.dart';
import 'package:agenda_medica/features/notificaciones/repositories/fake_notification_repository.dart';
import 'package:agenda_medica/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Session extends SessionNotifier {
  _Session(this.role, this.ci);

  final UserRole role;
  final String ci;

  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    role: role,
    accessToken: '$kFakeTokenPrefix$ci',
  );
}

class _Attentions extends FakeDoctorAttentionRepository {
  _Attentions() : super(latency: Duration.zero);

  final item = DoctorAttention.fromJson({
    'idAtencion': 5530,
    'fechaAtencion': '2026-11-10',
    'paciente': {
      'id': 101,
      'ci': '1.111.111-1',
      'nombre': 'Lucía',
      'apellido': 'Fernández',
    },
    'especialidad': {
      'id': 1,
      'nombre': 'Medicina General',
      'requierePase': false,
    },
    'afeccion': 'Control',
    'pases': <Object>[],
  });

  @override
  Future<List<DoctorAttention>> list(DoctorAttentionQuery query) async => [
    item,
  ];

  @override
  Future<DoctorAttention> get(int id) async => item;
}

/// Una sola consulta en el historial, la número 12.
class _Appointments extends FakeAppointmentHistoryRepository {
  _Appointments(this.db) : super(db, latency: Duration.zero);

  final FakeDatabase db;

  Appointment get _twelve {
    final a = db.appointments.first;
    return Appointment(
      id: 12,
      status: a.status,
      date: a.date,
      number: a.number,
      startMinutes: a.startMinutes,
      endMinutes: a.endMinutes,
      doctor: a.doctor,
      specialty: a.specialty,
      clinic: a.clinic,
      referralId: a.referralId,
      bookedAt: a.bookedAt,
      cancelledAt: a.cancelledAt,
      cancellationReason: a.cancellationReason,
    );
  }

  @override
  Future<AppointmentHistoryPage> list(AppointmentHistoryQuery query) async =>
      AppointmentHistoryPage(
        items: [_twelve],
        page: 0,
        size: query.size,
        total: 1,
      );

  @override
  Future<Appointment> get(int id) async => _twelve;
}

/// Una sola atención en la historia, la número 11.
class _MedicalHistory extends FakeMedicalHistoryRepository {
  _MedicalHistory() : super(latency: Duration.zero);

  final entry = MedicalHistoryEntry.fromJson({
    'idAtencion': 11,
    'fechaAtencion': '2026-11-09',
    'medicoId': 1,
    'medicoNombre': 'Carla',
    'medicoApellido': 'Méndez',
    'especialidad': {
      'id': 1,
      'nombre': 'Medicina General',
      'requierePase': false,
    },
    'afeccion': 'Control',
    'pases': <Object>[],
  });

  @override
  Future<List<MedicalHistoryEntry>> list(MedicalHistoryQuery query) async => [
    entry,
  ];

  @override
  Future<MedicalHistoryEntry> get(int id) async => entry;
}

/// Un solo número con consulta: la 501, de Ana Pérez (socio 101), que llegó.
class _Shifts extends FakeDoctorShiftRepository {
  @override
  Future<DoctorShiftNumbers> listNumbers(
    int shiftId, {
    bool? arrived,
    DoctorNumbersOrder order = DoctorNumbersOrder.time,
    bool ascending = true,
  }) async => DoctorShiftNumbers(
    shiftId: shiftId,
    items: [
      DoctorShiftNumber(
        numberId: 1,
        number: 1,
        startTime: '09:00',
        endTime: '09:20',
        appointmentId: 501,
        appointmentStatus: 'AGENDADA',
        patient: const DoctorPatient(
          id: 101,
          ci: '1.111.111-1',
          name: 'Ana',
          lastName: 'Pérez',
        ),
        arrivedAt: DateTime.utc(2026, 1, 1, 12, 40),
      ),
    ],
  );
}

/// El historial del navegador, armado con lo que informa la app.
class _Browser {
  _Browser(this.tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        if (call.method != 'routeInformationUpdated') return null;
        final args = (call.arguments as Map).cast<String, Object?>();
        final entry = (uri: args['uri']! as String, state: args['state']);
        reported.add(entry.uri);
        if (_index >= 0 && args['replace'] == true) {
          _entries[_index] = entry;
        } else {
          _entries.removeRange(_index + 1, _entries.length);
          _entries.add(entry);
          _index++;
        }
        return null;
      },
    );
  }

  final WidgetTester tester;
  final reported = <String>[];
  final _entries = <({String uri, Object? state})>[];
  int _index = -1;

  String get url => _entries[_index].uri;

  Future<void> back() => _move(-1);

  Future<void> forward() => _move(1);

  Future<void> _move(int step) async {
    _index += step;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        MethodCall('pushRouteInformation', {
          'location': _entries[_index].uri,
          'state': _entries[_index].state,
        }),
      ),
      (_) {},
    );
    await _settle(tester);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _App {
  _App(this.tester, this.browser, this.container);

  final WidgetTester tester;
  final _Browser browser;
  final ProviderContainer container;

  Future<void> go(String path) async {
    container.read(goRouterProvider).go(path);
    await _settle(tester);
  }

  Future<void> tap(Finder finder) async {
    expect(finder, findsOneWidget);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await _settle(tester);
  }

  /// Mis turnos con el turno del día elegido, que es lo que muestra los números.
  Future<void> openShift() async {
    await go('/medico/turnos');
    await tap(find.byKey(const Key('doctor-shift-1')));
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }
}

Future<_App> _start(WidgetTester tester, UserRole role) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final browser = _Browser(tester);
  final ci = switch (role) {
    UserRole.socio => '12345672',
    UserRole.funcionario => '23456783',
    UserRole.medico => '34567894',
    UserRole.administrador => '45678905',
  };
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        useFakesProvider.overrideWithValue(true),
        sessionProvider.overrideWith(() => _Session(role, ci)),
        doctorAttentionRepositoryProvider.overrideWith(
          (ref) async => _Attentions(),
        ),
        appointmentHistoryRepositoryProvider.overrideWith(
          (ref) async => _Appointments(ref.watch(fakeDatabaseProvider)),
        ),
        medicalHistoryRepositoryProvider.overrideWith(
          (ref) async => _MedicalHistory(),
        ),
        doctorShiftRepositoryProvider.overrideWith((ref) async => _Shifts()),
        notificationRepositoryProvider.overrideWith(
          (ref) async => FakeNotificationRepository(
            latency: Duration.zero,
            seed: [
              AppNotification(
                id: 1,
                type: 'AGENDA',
                title: 'Consulta agendada',
                consultaId: 12,
                content: 'Tenés una consulta.',
                createdAt: DateTime.utc(2026, 11, 1, 12),
              ),
            ],
          ),
        ),
      ],
      child: const MyApp(),
    ),
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MyApp)),
  );
  return _App(tester, browser, container);
}

Finder _in(Type screen, String text) => find.descendant(
  of: find.byType(screen),
  matching: find.textContaining(text),
);

const _resultUrl = '/medico/consultas/501/resultado';
const _historyUrl = '/medico/pacientes/101/historia';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  group('la barra muestra la pantalla de arriba', () {
    testWidgets('1. una atención del médico', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.go('/medico/atenciones');
      await app.tap(find.textContaining('Lucía Fernández'));
      expect(app.browser.url, '/medico/atenciones/5530');
      await app.close();
    });

    testWidgets('2. una consulta del socio', (tester) async {
      final app = await _start(tester, UserRole.socio);
      await app.go('/socio/consultas');
      await app.tap(find.byKey(const Key('appointment-12')));
      expect(app.browser.url, '/socio/consultas/12');
      await app.close();
    });

    testWidgets('3. una atención de la historia del socio', (tester) async {
      final app = await _start(tester, UserRole.socio);
      await app.go('/socio/historia');
      await app.tap(find.widgetWithText(OutlinedButton, 'Ver detalle'));
      expect(app.browser.url, '/socio/historia/11');
      await app.close();
    });

    testWidgets('4. una consulta abierta desde Avisos', (tester) async {
      final app = await _start(tester, UserRole.socio);
      await app.go('/socio/avisos');
      await app.tap(find.byKey(const Key('notification-1')));
      expect(app.browser.url, '/socio/consultas/12');
      await app.close();
    });

    testWidgets('5. la corrección de un consultorio', (tester) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/consultorios');
      await app.tap(find.byKey(const Key('clinic-edit-2')));
      expect(find.widgetWithText(TextField, 'Consultorio 7'), findsOneWidget);
      expect(app.browser.url, '/admin/consultorios/2/corregir');
      await app.close();
    });

    testWidgets('6. la edición de una novedad', (tester) async {
      final app = await _start(tester, UserRole.administrador);
      await app.go('/admin/cartelera');
      await app.tap(find.byKey(const ValueKey('admin-edit-1')));
      expect(app.browser.url, '/admin/cartelera/1/editar');
      await app.close();
    });

    testWidgets('7. Mi cuenta', (tester) async {
      final app = await _start(tester, UserRole.socio);
      await app.go('/socio/inicio');
      await app.tap(find.byTooltip('Mi cuenta'));
      expect(app.browser.url, '/cuenta');
      await app.close();
    });
  });

  group('el nombre del paciente no va en la dirección', () {
    testWidgets('8. el resultado de una consulta', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.openShift();
      await app.tap(find.byKey(const Key('doctor-number-1')));
      expect(_in(DoctorAppointmentResultScreen, 'Ana Pérez'), findsWidgets);
      expect(app.browser.url, _resultUrl);
      await app.close();
    });

    testWidgets('9. la historia de un paciente', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.openShift();
      await app.tap(find.byKey(const Key('patient-history-501')));
      expect(_in(DoctorPatientHistoryScreen, 'Ana Pérez'), findsWidgets);
      expect(app.browser.url, _historyUrl);
      await app.close();
    });

    testWidgets('11. ninguna dirección informada lleva un nombre', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.medico);
      await app.openShift();
      await app.tap(find.byKey(const Key('doctor-number-1')));
      await app.browser.back();
      await app.tap(find.byKey(const Key('patient-history-501')));

      expect(app.browser.reported, containsAll([_resultUrl, _historyUrl]));
      for (final url in app.browser.reported) {
        expect(url, isNot(contains('Ana')));
        expect(url, isNot(contains('P%C3%A9rez')));
        expect(url, isNot(contains('Pérez')));
        expect(url, isNot(contains('paciente=')));
      }
      await app.close();
    });
  });

  group('llegar por la dirección, sin los datos del push', () {
    testWidgets('10. el resultado abre sin nombre', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.go(_resultUrl);
      expect(tester.takeException(), isNull);
      expect(find.byType(DoctorAppointmentResultScreen), findsOneWidget);
      expect(
        _in(DoctorAppointmentResultScreen, 'Resultado de la consulta'),
        findsWidgets,
      );
      expect(_in(DoctorAppointmentResultScreen, 'Ana'), findsNothing);
      await app.close();
    });

    testWidgets('10. la historia abre sin nombre y con sus datos', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.medico);
      await app.go(_historyUrl);
      expect(tester.takeException(), isNull);
      expect(find.byType(DoctorPatientHistoryScreen), findsOneWidget);
      expect(_in(DoctorPatientHistoryScreen, 'Historia clínica'), findsWidgets);
      expect(_in(DoctorPatientHistoryScreen, 'Ana'), findsNothing);
      await app.close();
    });
  });

  group('resguardos', () {
    testWidgets('Atrás desde una atención conserva el filtro', (tester) async {
      final app = await _start(tester, UserRole.medico);
      await app.go('/medico/atenciones');
      final field = find.byKey(const Key('attentions-patient-field'));
      await tester.enterText(field, 'Ana');
      await app.tap(find.byKey(const Key('attentions-search')));
      await app.tap(find.textContaining('Lucía Fernández'));

      await app.browser.back();

      expect(app.browser.url, '/medico/atenciones');
      expect(
        find.descendant(of: field, matching: find.text('Ana')),
        findsOneWidget,
      );
      await app.close();
    });

    testWidgets('Atrás desde un aviso vuelve a Avisos', (tester) async {
      final app = await _start(tester, UserRole.socio);
      await app.go('/socio/avisos');
      await app.tap(find.byKey(const Key('notification-1')));

      await app.browser.back();

      expect(app.browser.url, '/socio/avisos');
      expect(find.byKey(const Key('notification-1')), findsOneWidget);
      await app.close();
    });

    testWidgets('renovar la sesión conserva el nombre del paciente', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.medico);
      await app.openShift();
      await app.tap(find.byKey(const Key('patient-history-501')));

      app.container
          .read(sessionProvider.notifier)
          .setAuthenticated(accessToken: 'otro-token', role: UserRole.medico);
      await _settle(tester);

      expect(find.byType(DoctorPatientHistoryScreen), findsOneWidget);
      expect(_in(DoctorPatientHistoryScreen, 'Ana Pérez'), findsWidgets);
      await app.close();
    });

    testWidgets('Atrás y Adelante conservan el nombre del paciente', (
      tester,
    ) async {
      final app = await _start(tester, UserRole.medico);
      await app.openShift();
      await app.tap(find.byKey(const Key('patient-history-501')));

      await app.browser.back();
      await app.browser.forward();

      expect(_in(DoctorPatientHistoryScreen, 'Ana Pérez'), findsWidgets);
      await app.close();
    });
  });
}
