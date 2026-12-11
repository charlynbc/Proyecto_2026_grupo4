import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/features/agenda/screens/appointment_detail_screen.dart';
import 'package:agenda_medica/features/agenda/screens/appointments_pending_screen.dart';
import 'package:agenda_medica/features/auth/models/access_type.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/auth/screens/login_screen.dart';
import 'package:agenda_medica/features/auth/screens/splash_screen.dart';
import 'package:agenda_medica/features/cuenta/screens/edit_account_screen.dart';
import 'package:agenda_medica/features/medico/screens/doctor_appointment_result_screen.dart';
import 'package:agenda_medica/features/medico/screens/doctor_attention_detail_screen.dart';
import 'package:agenda_medica/features/novedades/screens/announcement_detail_screen.dart';
import 'package:agenda_medica/features/turnos/screens/shifts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// Una sesión que arranca verificándose, como al recargar la página, y que la
/// prueba resuelve a mano: no hay pedido de renovación.
class _ColdStartSession extends SessionNotifier {
  @override
  SessionState build() => const SessionState(status: SessionStatus.checking);

  void signIn(UserRole role) =>
      setAuthenticated(accessToken: 'sesion-${role.name}', role: role);
}

/// Abre [location] con la sesión todavía verificándose, como un F5 o una
/// dirección pegada en una pestaña nueva. Mientras tanto se ve la carga, que
/// tiene una animación: por eso no se espera a que todo quede quieto.
Future<ProviderContainer> _coldStart(
  WidgetTester tester,
  String location,
) async {
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      useFakesProvider.overrideWithValue(true),
      sessionProvider.overrideWith(_ColdStartSession.new),
    ],
  );
  addTearDown(() async {
    await unmountApp(tester);
    container.dispose();
  });
  container.read(goRouterProvider).go(location);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) =>
            MaterialApp.router(routerConfig: ref.watch(goRouterProvider)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return container;
}

_ColdStartSession _session(ProviderContainer container) =>
    container.read(sessionProvider.notifier) as _ColdStartSession;

/// Deja terminar las cargas: los repositorios falsos tardan unos cientos de
/// milisegundos y la prueba no puede terminar con un pedido en curso.
Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Future<void> _signIn(
  WidgetTester tester,
  ProviderContainer container,
  UserRole role,
) async {
  _session(container).signIn(role);
  await _settle(tester);
}

Future<void> _noSession(
  WidgetTester tester,
  ProviderContainer container,
) async {
  _session(container).clear();
  await _settle(tester);
}

void main() {
  group('con la sesión verificada vuelve a la pantalla pedida', () {
    testWidgets('un listado', (tester) async {
      final container = await _coldStart(tester, '/funcionario/turnos');
      expect(locationOf(container), '/?destino=%2Ffuncionario%2Fturnos');
      expect(find.byType(SplashScreen), findsOneWidget);

      await _signIn(tester, container, UserRole.funcionario);

      expect(locationOf(container), '/funcionario/turnos');
      expect(find.byType(ShiftsScreen), findsOneWidget);
    });

    testWidgets('un detalle que se abre con go', (tester) async {
      final container = await _coldStart(tester, '/socio/consultas/5');
      expect(locationOf(container), '/?destino=%2Fsocio%2Fconsultas%2F5');

      await _signIn(tester, container, UserRole.socio);

      expect(locationOf(container), '/socio/consultas/5');
      expect(find.byType(AppointmentDetailScreen), findsOneWidget);
    });

    testWidgets('un detalle que se abre con push', (tester) async {
      final container = await _coldStart(tester, '/medico/atenciones/3');
      expect(locationOf(container), '/?destino=%2Fmedico%2Fatenciones%2F3');

      await _signIn(tester, container, UserRole.medico);

      expect(locationOf(container), '/medico/atenciones/3');
      expect(find.byType(DoctorAttentionDetailScreen), findsOneWidget);
    });

    testWidgets('un detalle con query la conserva', (tester) async {
      final container = await _coldStart(
        tester,
        '/socio/cartelera/7?desde=cartelera',
      );
      expect(
        locationOf(container),
        '/?destino=%2Fsocio%2Fcartelera%2F7%3Fdesde%3Dcartelera',
      );

      await _signIn(tester, container, UserRole.socio);

      expect(locationOf(container), '/socio/cartelera/7?desde=cartelera');
      expect(find.byType(AnnouncementDetailScreen), findsOneWidget);
    });

    testWidgets('editar la cuenta', (tester) async {
      final container = await _coldStart(tester, '/cuenta/editar');
      expect(locationOf(container), '/?destino=%2Fcuenta%2Feditar');

      await _signIn(tester, container, UserRole.administrador);

      expect(locationOf(container), '/cuenta/editar');
      expect(find.byType(EditAccountScreen), findsOneWidget);
    });

    testWidgets('el resultado del médico, sin el nombre del paciente', (
      tester,
    ) async {
      final container = await _coldStart(
        tester,
        '/medico/consultas/9/resultado',
      );
      expect(
        locationOf(container),
        '/?destino=%2Fmedico%2Fconsultas%2F9%2Fresultado',
      );

      await _signIn(tester, container, UserRole.medico);

      expect(locationOf(container), '/medico/consultas/9/resultado');
      expect(find.byType(DoctorAppointmentResultScreen), findsOneWidget);
      expect(find.textContaining('Paciente:'), findsNothing);
    });
  });

  group('cuando no corresponde, no vuelve a la pantalla pedida', () {
    testWidgets('sin sesión va al login', (tester) async {
      final container = await _coldStart(tester, '/socio/consultas/5');

      await _noSession(tester, container);

      expect(locationOf(container), '/login');
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('sin sesión, el login de empleados conserva su acceso', (
      tester,
    ) async {
      final container = await _coldStart(tester, '/login?acceso=empleado');
      expect(locationOf(container), '/?destino=%2Flogin%3Facceso%3Dempleado');

      await _noSession(tester, container);

      expect(locationOf(container), '/login?acceso=empleado');
      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).access,
        AccessType.empleado,
      );
    });

    testWidgets('otro rol va al Inicio del suyo', (tester) async {
      final container = await _coldStart(tester, '/admin/usuarios');
      expect(locationOf(container), '/?destino=%2Fadmin%2Fusuarios');

      await _signIn(tester, container, UserRole.socio);

      expect(locationOf(container), '/socio/inicio');
    });

    testWidgets('un id que no es un número va al listado', (tester) async {
      final container = await _coldStart(tester, '/socio/consultas/abc');
      expect(locationOf(container), '/?destino=%2Fsocio%2Fconsultas%2Fabc');

      await _signIn(tester, container, UserRole.socio);

      expect(locationOf(container), '/socio/consultas');
      expect(find.byType(AppointmentsPendingScreen), findsOneWidget);
    });

    testWidgets('la cuenta que entra después de cerrar sesión no hereda la '
        'pantalla', (tester) async {
      final container = await _coldStart(tester, '/socio/consultas/5');
      await _signIn(tester, container, UserRole.socio);
      expect(locationOf(container), '/socio/consultas/5');

      await _noSession(tester, container);
      expect(locationOf(container), '/login');

      await _signIn(tester, container, UserRole.administrador);
      expect(locationOf(container), '/admin/inicio');
    });

    testWidgets('un destino que apunta a otro destino no da vueltas', (
      tester,
    ) async {
      final container = await _coldStart(
        tester,
        '/?destino=%2F%3Fdestino%3D%252Fsocio%252Fconsultas',
      );
      expect(
        locationOf(container),
        '/?destino=%2F%3Fdestino%3D%252Fsocio%252Fconsultas',
      );

      await _signIn(tester, container, UserRole.socio);

      expect(locationOf(container), '/socio/inicio');
      expect(tester.takeException(), isNull);
    });
  });
}
