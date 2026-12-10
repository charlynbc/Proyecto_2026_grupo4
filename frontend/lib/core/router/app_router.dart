import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/agenda/screens/appointments_pending_screen.dart';
import '../../features/agenda/screens/appointment_detail_screen.dart';
import '../../features/agenda/screens/availability_screen.dart';
import '../../features/agendas/screens/schedule_routes.dart';
import '../../features/agendas/screens/schedules_screen.dart';
import '../../features/auth/models/access_type.dart';
import '../../features/auth/models/user_role.dart';
import '../config/app_config.dart';
import '../../features/auth/providers/session_provider.dart';
import '../../features/auth/screens/confirm_email_change_screen.dart';
import '../../features/auth/screens/first_login_activation_screen.dart';
import '../../features/auth/screens/first_login_request_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/password_recovery_complete_screen.dart';
import '../../features/auth/screens/password_recovery_request_screen.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/consultorios/screens/clinics_screen.dart';
import '../../features/consultorios/screens/clinic_import_screen.dart';
import '../../features/consultorios/screens/edit_clinic_screen.dart';
import '../../features/consultorios/screens/new_clinic_screen.dart';
import '../../features/cuenta/screens/account_routes.dart';
import '../../features/cuenta/screens/account_screen.dart';
import '../../features/cuenta/screens/edit_account_screen.dart';
import '../../features/cuenta/screens/change_password_screen.dart';
import '../../features/estadisticas/screens/statistics_screen.dart';
import '../../features/medico/screens/doctor_appointment_result_screen.dart';
import '../../features/notificaciones/providers/notification_list_provider.dart';
import '../../features/notificaciones/screens/debug_push_screen.dart';
import '../../features/notificaciones/screens/notifications_screen.dart';
import '../../features/medico/screens/doctor_attention_routes.dart';
import '../../features/medico/screens/doctor_attentions_screen.dart';
import '../../features/medico/screens/doctor_attention_detail_screen.dart';
import '../../features/medico/screens/doctor_referral_routes.dart';
import '../../features/medico/screens/doctor_referrals_screen.dart';
import '../../features/medico/screens/doctor_history_routes.dart';
import '../../features/medico/screens/doctor_patient_history_screen.dart';
import '../../features/medico/screens/doctor_result_routes.dart';
import '../../features/historia_clinica/screens/medical_history_screen.dart';
import '../../features/historia_clinica/screens/medical_history_detail_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/novedades/screens/admin_announcement_detail_screen.dart';
import '../../features/novedades/screens/announcement_detail_screen.dart';
import '../../features/novedades/screens/admin_announcements_screen.dart';
import '../../features/novedades/screens/announcement_validity_screen.dart';
import '../../features/novedades/screens/carousel_selection_screen.dart';
import '../../features/novedades/screens/edit_announcement_screen.dart';
import '../../features/novedades/screens/announcements_screen.dart';
import '../../features/novedades/screens/new_announcement_screen.dart';
import '../../features/medico/screens/doctor_shifts_screen.dart';
import '../../features/especialidades/screens/edit_specialty_screen.dart';
import '../../features/especialidades/screens/new_specialty_screen.dart';
import '../../features/especialidades/screens/specialty_import_screen.dart';
import '../../features/especialidades/screens/specialties_screen.dart';
import '../../features/llegada/screens/arrival_screen.dart';
import '../../features/turnos/screens/new_weekly_shift_screen.dart';
import '../../features/turnos/screens/reinstate_shifts_screen.dart';
import '../../features/turnos/screens/shift_routes.dart';
import '../../features/turnos/screens/shifts_screen.dart';
import '../../features/turnos/screens/suspend_shifts_screen.dart';
import '../../features/turnos/screens/weekly_shift_detail_screen.dart';
import '../../features/usuarios/screens/edit_user_screen.dart';
import '../../features/usuarios/screens/new_user_screen.dart';
import '../../features/usuarios/screens/user_import_screen.dart';
import '../../features/usuarios/screens/user_routes.dart';
import '../../features/usuarios/screens/users_screen.dart';
import '../widgets/bottom_system_inset.dart';
import '../widgets/coming_soon_screen.dart';
import 'app_sections.dart';
import 'app_shell.dart';

const String kLoginPath = '/login';
const String kFirstLoginPath = '/primer-ingreso';
const String kFirstLoginRequestPath = '/primer-ingreso/solicitar';

bool _isFirstLoginPath(String path) =>
    path == kFirstLoginPath || path == kFirstLoginRequestPath;

const String kRecoveryPath = '/recuperacion';
const String kRecoveryRequestPath = '/recuperacion/solicitar';

bool _isRecoveryPath(String path) =>
    path == kRecoveryPath || path == kRecoveryRequestPath;

const String kEmailChangePath = '/cambio-correo';

const String kDoctorShiftsPath = '/medico/turnos';
const String kArrivalPath = '/funcionario/llegada';

/// Parámetro de la pantalla de carga con la dirección pedida mientras se
/// verifica la sesión (F5 o una dirección pegada en la web).
const String kDestinationParam = 'destino';

/// Largo máximo de un destino; uno más largo se descarta.
const int kMaxDestinationLength = 2000;

/// [location] si es un destino aceptable: una dirección de la app que empieza
/// con una sola `/`, sin esquema, espacios ni caracteres de control, que no
/// es la raíz ni otra dirección de la carga, y de hasta
/// [kMaxDestinationLength] caracteres. Si no, `null`.
String? _validDestination(String? location) {
  if (location == null ||
      location.length < 2 ||
      location.length > kMaxDestinationLength ||
      !location.startsWith('/')) {
    return null;
  }
  final second = location[1];
  if (second == '/' || second == r'\' || second == '?') return null;
  if (location.contains('://')) return null;
  if (RegExp(r'[\s\x00-\x1F\x7F]').hasMatch(location)) return null;
  return location;
}

/// La dirección completa de [uri], con su query: lo que se guarda como
/// destino.
String _locationOf(Uri uri) =>
    uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;

/// A dónde redirigir según la sesión y la ruta pedida, o `null` si se puede
/// entrar. Es el guard del router: solo comodidad de navegación, la
/// autorización real es del servidor.
///
/// - Verificando la sesión: todo va a la pantalla de carga, salvo el
///   primer ingreso y la recuperación de contraseña, para no perder el
///   `token` del enlace del correo. La dirección pedida queda en
///   `/?destino=...` para volver a ella al terminar.
/// - Sin sesión: solo `/login`, el primer ingreso y la recuperación; todo lo
///   demás va a login. Desde la carga, si el destino era `/login`, se vuelve
///   a él con su query (el acceso de empleados).
/// - Con sesión: las pantallas de acceso y la raíz van a la home del rol, y
///   las rutas de otro rol también. Solo el administrador puede crear una
///   novedad; los demás vuelven al listado si abren la ruta en su Cartelera.
///   Desde la carga se va al destino, si es válido, después de pasarlo por
///   este mismo guardián: no abre nada que el rol no pueda ver.
/// - El destino solo se guarda al arrancar, que es lo único que verifica la
///   sesión. Cerrar sesión o que se venza no lo guarda: la cuenta que entra
///   después no hereda la pantalla de otra.
/// - El enlace de cambio de correo se abre con o sin sesión y también
///   mientras se verifica: quien lo abre desde el correo puede tener la
///   sesión iniciada. Sin token no tiene nada que mostrar y va a la raíz.
String? redirectFor(SessionState session, Uri uri) {
  final path = uri.path;
  final hasToken = (uri.queryParameters['token'] ?? '').isNotEmpty;
  if (path == kEmailChangePath) return hasToken ? null : '/';
  final destination = path == '/'
      ? _validDestination(uri.queryParameters[kDestinationParam])
      : null;
  switch (session.status) {
    case SessionStatus.checking:
      if (path == '/' || _isFirstLoginPath(path) || _isRecoveryPath(path)) {
        return null;
      }
      final requested = _validDestination(_locationOf(uri));
      return requested == null
          ? '/'
          : Uri(
              path: '/',
              queryParameters: {kDestinationParam: requested},
            ).toString();
    case SessionStatus.unauthenticated:
      if (destination != null && Uri.parse(destination).path == kLoginPath) {
        return destination;
      }
      if (path == kFirstLoginPath && !hasToken) return kFirstLoginRequestPath;
      if (path == kRecoveryPath && !hasToken) return kRecoveryRequestPath;
      return path == kLoginPath ||
              _isFirstLoginPath(path) ||
              _isRecoveryPath(path)
          ? null
          : kLoginPath;
    case SessionStatus.authenticated:
      final role = session.role!;
      if (destination != null) {
        return redirectFor(session, Uri.parse(destination)) ?? destination;
      }
      if (path == '/' ||
          path == kLoginPath ||
          _isFirstLoginPath(path) ||
          _isRecoveryPath(path)) {
        return role.homePath;
      }
      final owner = UserRole.fromPath(path);
      if (owner != null && (owner != role || path == owner.routePrefix)) {
        return role.homePath;
      }
      if (role != UserRole.administrador &&
          path == '${role.announcementsPath}/nueva') {
        return role.announcementsPath;
      }
      return null;
  }
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _SessionRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  // En la web la barra de direcciones muestra la pantalla de arriba, también
  // la abierta con `push` (un detalle sobre su listado). Sin esto mostraría el
  // listado. Las rutas empujadas son todas rutas declaradas, así que cada
  // dirección se puede volver a abrir. Es un valor global de go_router y no
  // cambia la pila ni el botón Atrás.
  GoRouter.optionURLReflectsImperativeAPIs = true;

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshListenable,
    redirect: (context, state) =>
        redirectFor(ref.read(sessionProvider), state.uri),
    errorBuilder: (context, state) => const _NotFoundScreen(),
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(
        path: kLoginPath,
        builder: (context, state) => LoginScreen(
          access: AccessType.fromQuery(state.uri.queryParameters['acceso']),
          accountActivated: state.uri.queryParameters['activada'] == '1',
          passwordRecovered: state.uri.queryParameters['recuperada'] == '1',
        ),
      ),
      GoRoute(
        path: kEmailChangePath,
        builder: (context, state) => ConfirmEmailChangeScreen(
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      // Común a los cuatro roles: `redirectFor` la deja pasar con sesión
      // porque no es el prefijo de ningún rol, y sin sesión manda al login.
      GoRoute(
        path: kAccountPath,
        builder: (context, state) =>
            const BottomSystemInset(child: AccountScreen()),
      ),
      GoRoute(
        path: kAccountEditPath,
        builder: (context, state) =>
            const BottomSystemInset(child: EditAccountScreen()),
      ),
      GoRoute(
        path: kAccountPasswordPath,
        builder: (context, state) =>
            const BottomSystemInset(child: ChangePasswordScreen()),
      ),
      GoRoute(
        path: kRecoveryPath,
        builder: (context, state) => PasswordRecoveryCompleteScreen(
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      // Hermana y no hija de la anterior: una subruta apila la del enlace del
      // correo (con el token vacío) debajo, y el atrás de Android la mostraría.
      GoRoute(
        path: kRecoveryRequestPath,
        builder: (context, state) => PasswordRecoveryRequestScreen(
          access: AccessType.fromQuery(state.uri.queryParameters['acceso']),
        ),
      ),
      GoRoute(
        path: kFirstLoginPath,
        builder: (context, state) => FirstLoginActivationScreen(
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      // Hermana por el mismo motivo que la de recuperación.
      GoRoute(
        path: kFirstLoginRequestPath,
        builder: (context, state) => FirstLoginRequestScreen(
          access: AccessType.fromQuery(state.uri.queryParameters['acceso']),
        ),
      ),
      // El guard de `redirectFor` deja entrar solo al médico: el prefijo
      // `/medico` es de ese rol.
      GoRoute(
        path: kDoctorResultPath,
        // Un id que no es un número vuelve a "Mis turnos".
        redirect: (context, state) =>
            _appointmentId(state) == null ? kDoctorShiftsPath : null,
        builder: (context, state) => BottomSystemInset(
          child: DoctorAppointmentResultScreen(
            appointmentId: _appointmentId(state)!,
            patientName: _patientName(state),
          ),
        ),
      ),
      GoRoute(
        path: kDoctorPatientHistoryPath,
        redirect: (context, state) =>
            _socioId(state) == null ? kDoctorShiftsPath : null,
        builder: (context, state) => BottomSystemInset(
          child: DoctorPatientHistoryScreen(
            socioId: _socioId(state)!,
            patientName: _patientName(state),
          ),
        ),
      ),
      GoRoute(
        path: kDoctorAttentionPath,
        redirect: (context, state) =>
            _appointmentId(state) == null ? kDoctorAttentionsPath : null,
        builder: (context, state) => BottomSystemInset(
          child: DoctorAttentionDetailScreen(id: _appointmentId(state)!),
        ),
      ),
      GoRoute(
        path: '${UserRole.administrador.announcementsPath}/nueva',
        builder: (context, state) =>
            const BottomSystemInset(child: NewAnnouncementScreen()),
      ),
      GoRoute(
        path: '${UserRole.administrador.announcementsPath}/carrusel',
        builder: (context, state) =>
            const BottomSystemInset(child: CarouselSelectionScreen()),
      ),
      GoRoute(
        path: '${UserRole.administrador.announcementsPath}/:id/vigencia',
        redirect: (context, state) => _appointmentId(state) == null
            ? UserRole.administrador.announcementsPath
            : null,
        builder: (context, state) => BottomSystemInset(
          child: AnnouncementValidityScreen(id: _appointmentId(state)!),
        ),
      ),
      GoRoute(
        path: '${UserRole.administrador.announcementsPath}/:id/editar',
        redirect: (context, state) => _appointmentId(state) == null
            ? UserRole.administrador.announcementsPath
            : null,
        builder: (context, state) => BottomSystemInset(
          child: EditAnnouncementScreen(id: _appointmentId(state)!),
        ),
      ),
      // Solo con USE_FAKES: simula el toque de un push para probar a mano.
      if (ref.read(useFakesProvider))
        GoRoute(
          path: kDebugPushPath,
          builder: (context, state) => const DebugPushScreen(),
        ),
      for (final role in UserRole.values) _roleShell(role),
    ],
  );
});

/// El shell de un rol: una rama por sección. Las que todavía no tienen
/// pantalla muestran "Próximamente".
RouteBase _roleShell(UserRole role) {
  return StatefulShellRoute.indexedStack(
    builder: (context, state, navigationShell) => AppShell(
      navigationShell: navigationShell,
      sections: role.sections,
      role: role,
      onSectionReopened: (context, section) {
        // Al volver a la pestaña de Avisos se empieza por la primera página.
        // El nuevo pedido lo hace la propia lista cuando vuelve a verse
        // (`notificationListProvider`), y solo de la página que se mira.
        if (section.slug == 'avisos') {
          ProviderScope.containerOf(context)
              .read(notificationListReopenedProvider.notifier)
              .reopened();
        }
      },
    ),
    branches: [
      for (final section in role.sections)
        StatefulShellBranch(routes: [_sectionRoute(role, section)]),
    ],
  );
}

/// La ruta de una sección. Las del administrador (usuarios, especialidades,
/// consultorios y estadísticas) y las de turnos y agendas del funcionario
/// tienen su pantalla y, algunas, sus subrutas; el resto muestra
/// "Próximamente".
GoRoute _sectionRoute(UserRole role, AppSection section) {
  final path = role.sectionPath(section);
  if (section.slug == 'inicio') {
    return GoRoute(
      path: path,
      builder: (context, state) => HomeScreen(role: role),
    );
  }
  if (path == role.announcementsPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => role == UserRole.administrador
          ? const AdminAnnouncementsScreen()
          : AnnouncementsScreen(role: role),
      routes: [
        GoRoute(
          path: ':id',
          // El administrador ve cualquier novedad, también las programadas y
          // las vencidas: no usa el detalle público.
          builder: (context, state) => role == UserRole.administrador
              ? AdminAnnouncementDetailScreen(id: _appointmentId(state))
              : AnnouncementDetailScreen(
                  id: _appointmentId(state),
                  role: role,
                  backToList:
                      role != UserRole.socio ||
                      state.uri.queryParameters['desde'] == 'cartelera',
                ),
        ),
      ],
    );
  }
  if (role == UserRole.funcionario && path == kShiftsPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => const ShiftsScreen(),
      routes: [
        // `nuevo`, `suspender` y `rehabilitar` (un segmento) y
        // `configuracion/:id` (dos) no se pisan.
        GoRoute(
          path: 'rehabilitar',
          builder: (context, state) => const ReinstateShiftsScreen(),
        ),
        GoRoute(
          path: 'nuevo',
          builder: (context, state) => const NewWeeklyShiftScreen(),
        ),
        GoRoute(
          path: 'suspender',
          builder: (context, state) => const SuspendShiftsScreen(),
        ),
        GoRoute(
          path: 'configuracion/:id',
          // Un id que no es un número no abre el detalle: vuelve al listado.
          redirect: (context, state) =>
              _weeklyShiftId(state) == null ? kShiftsPath : null,
          builder: (context, state) =>
              WeeklyShiftDetailScreen(id: _weeklyShiftId(state)!),
        ),
      ],
    );
  }
  if (role == UserRole.funcionario && path == kSchedulesPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => const SchedulesScreen(),
    );
  }
  if (role == UserRole.administrador) {
    switch (path) {
      case kUsersPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const UsersScreen(),
          routes: [
            GoRoute(
              path: 'nuevo',
              builder: (context, state) => const NewUserScreen(),
            ),
            GoRoute(
              path: 'importar',
              builder: (context, state) => const UserImportScreen(),
            ),
            GoRoute(
              path: ':id/corregir',
              builder: (context, state) => EditUserScreen(
                id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
          ],
        );
      case kSpecialtiesPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const SpecialtiesScreen(),
          routes: [
            GoRoute(
              path: 'nueva',
              builder: (context, state) => const NewSpecialtyScreen(),
            ),
            GoRoute(
              path: 'importar',
              builder: (context, state) => const SpecialtyImportScreen(),
            ),
            GoRoute(
              path: ':id/corregir',
              builder: (context, state) => EditSpecialtyScreen(
                id: int.tryParse(state.pathParameters['id'] ?? ''),
              ),
            ),
          ],
        );
      case kClinicsPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const ClinicsScreen(),
          routes: [
            GoRoute(
              path: 'nuevo',
              builder: (context, state) => const NewClinicScreen(),
            ),
            GoRoute(
              path: 'importar',
              builder: (context, state) => const ClinicImportScreen(),
            ),
            GoRoute(
              path: ':id/corregir',
              builder: (context, state) => EditClinicScreen(
                id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
          ],
        );
      case kStatisticsPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const StatisticsScreen(),
        );
    }
  }
  if (role == UserRole.funcionario && path == kArrivalPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => const ArrivalScreen(),
    );
  }
  if (role == UserRole.medico && path == kDoctorShiftsPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => const DoctorShiftsScreen(),
    );
  }
  if (role == UserRole.medico && path == kDoctorReferralsPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => const DoctorReferralsScreen(),
    );
  }
  if (role == UserRole.medico && path == kDoctorAttentionsPath) {
    return GoRoute(
      path: path,
      builder: (context, state) => const DoctorAttentionsScreen(),
    );
  }
  if (role == UserRole.socio) {
    switch (path) {
      case '/socio/historia':
        return GoRoute(
          path: path,
          builder: (context, state) => const MedicalHistoryScreen(),
          routes: [
            GoRoute(
              path: ':id',
              redirect: (context, state) {
                final id = int.tryParse(state.pathParameters['id'] ?? '');
                return id == null || id <= 0 ? '/socio/historia' : null;
              },
              builder: (context, state) => MedicalHistoryDetailScreen(
                id: int.parse(state.pathParameters['id']!),
              ),
            ),
          ],
        );
      case kAvailabilityPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const AvailabilityScreen(),
        );
      case kNotificationsPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const NotificationsScreen(),
        );
      case kAppointmentsPath:
        return GoRoute(
          path: path,
          builder: (context, state) => const AppointmentsPendingScreen(),
          routes: [
            GoRoute(
              path: ':id',
              redirect: (context, state) =>
                  _appointmentId(state) == null ? kAppointmentsPath : null,
              builder: (context, state) =>
                  AppointmentDetailScreen(id: _appointmentId(state)!),
            ),
          ],
        );
    }
  }
  return GoRoute(
    path: path,
    builder: (context, state) => ComingSoonScreen(title: section.label),
  );
}

/// El `:id` de la ruta del detalle de un turno semanal, o `null` si no son
/// solo dígitos (o no entra en un entero).
int? _weeklyShiftId(GoRouterState state) {
  final text = state.pathParameters['id'] ?? '';
  return RegExp(r'^\d+$').hasMatch(text) ? int.tryParse(text) : null;
}

int? _appointmentId(GoRouterState state) {
  final text = state.pathParameters['id'] ?? '';
  final id = RegExp(r'^\d+$').hasMatch(text) ? int.tryParse(text) : null;
  return id != null && id > 0 ? id : null;
}

/// El nombre del paciente que mandó quien abrió la pantalla en `extra`, o
/// `null` si se llegó por la dirección (F5, enlace pegado) y no hay nombre.
String? _patientName(GoRouterState state) {
  final extra = state.extra;
  return extra is String && extra.isNotEmpty ? extra : null;
}

int? _socioId(GoRouterState state) {
  final text = state.pathParameters['socioId'] ?? '';
  final id = RegExp(r'^\d+$').hasMatch(text) ? int.tryParse(text) : null;
  return id != null && id > 0 ? id : null;
}

/// Puente entre sessionProvider y GoRouter: cada cambio de sesión notifica a
/// GoRouter para que vuelva a correr `redirect` sobre la ubicación actual.
/// Sin esto, `redirect` sigue siendo correcto pero nunca se re-evalúa solo,
/// así que la navegación no reacciona a login/logout/expiración hasta la
/// próxima navegación manual.
class _SessionRefreshListenable extends ChangeNotifier {
  _SessionRefreshListenable(Ref ref) {
    ref.listen(sessionProvider, (_, _) => notifyListeners());
  }
}

class _NotFoundScreen extends ConsumerWidget {
  const _NotFoundScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(sessionProvider).role;
    return Scaffold(
      appBar: AppBar(title: const Text('Página no encontrada')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'No encontramos la página que buscás. Volvé al inicio y '
                'elegí una sección del menú.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go(role?.homePath ?? kLoginPath),
                child: const Text('Volver al inicio'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
