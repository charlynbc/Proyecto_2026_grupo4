import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/core/theme/app_theme.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/cuenta/providers/account_repository_provider.dart';
import 'package:agenda_medica/features/novedades/models/announcement.dart';
import 'package:agenda_medica/features/novedades/models/announcement_detail.dart';
import 'package:agenda_medica/features/novedades/models/announcement_page.dart';
import 'package:agenda_medica/features/novedades/providers/announcements_provider.dart';
import 'package:agenda_medica/features/novedades/repositories/fake_announcements_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/load_roboto.dart';
import '../../helpers/pump_app.dart';
import '../cuenta/account_test_support.dart' show RecordingAccountRepository;

class _Session extends SessionNotifier {
  _Session(this.role);

  final UserRole role;

  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    role: role,
    accessToken: 'sesion-de-prueba',
  );
}

class _News extends FakeAnnouncementsRepository {
  @override
  Future<AnnouncementPage> list({int page = 0}) async =>
      AnnouncementPage(items: [], page: page, total: 0);

  @override
  Future<List<Announcement>> carousel() async => [];

  @override
  Future<AnnouncementDetail> detail(int id) async => AnnouncementDetail(
    id: id,
    title: 'Campaña de vacunación',
    summary: 'Comienza el lunes',
    text: 'Texto de la novedad.',
    publishedAt: DateTime.utc(2026, 11, 3, 12),
    images: const [],
  );
}

Future<ProviderContainer> _pumpDetail(
  WidgetTester tester,
  UserRole role,
  String path, {
  double width = 1280,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      useFakesProvider.overrideWithValue(true),
      sessionProvider.overrideWith(() => _Session(role)),
      accountRepositoryProvider.overrideWith(
        (ref) async => RecordingAccountRepository(),
      ),
      announcementsRepositoryProvider.overrideWith((ref) async => _News()),
    ],
  );
  addTearDown(() async {
    await unmountApp(tester);
    container.dispose();
  });
  final router = container.read(goRouterProvider)..go(path);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: appTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(loadRoboto);

  group('el enlace de volver ya no está en el detalle', () {
    for (final (role, path) in [
      (UserRole.socio, '/socio/cartelera/42?desde=cartelera'),
      (UserRole.socio, '/socio/cartelera/42?desde=inicio'),
      (UserRole.socio, '/socio/cartelera/42'),
      (UserRole.funcionario, '/funcionario/cartelera/42'),
      (UserRole.medico, '/medico/cartelera/42'),
    ]) {
      testWidgets('${role.name} en $path', (tester) async {
        await _pumpDetail(tester, role, path);

        expect(find.text('Campaña de vacunación'), findsOneWidget);
        // Los textos del enlace eliminado, escritos a mano: si alguno
        // reaparece, falla.
        expect(find.text('Volver a novedades'), findsNothing);
        expect(find.text('Volver al Inicio'), findsNothing);
        expect(
          find.widgetWithText(TextButton, 'Volver a novedades'),
          findsNothing,
        );
        expect(
          find.widgetWithText(TextButton, 'Volver al Inicio'),
          findsNothing,
        );
        // Queda la flecha de la barra superior.
        expect(find.byType(BackButton), findsNothing);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.arrow_back),
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      });
    }
  });

  group('la flecha de la barra superior', () {
    for (final (role, path, tooltip, destination) in [
      (
        UserRole.socio,
        '/socio/cartelera/42?desde=cartelera',
        'Volver a novedades',
        '/socio/cartelera',
      ),
      (
        UserRole.socio,
        '/socio/cartelera/42?desde=inicio',
        'Volver al Inicio',
        '/socio/inicio',
      ),
      (
        UserRole.socio,
        '/socio/cartelera/42',
        'Volver al Inicio',
        '/socio/inicio',
      ),
      (
        UserRole.funcionario,
        '/funcionario/cartelera/42',
        'Volver a novedades',
        '/funcionario/cartelera',
      ),
      (
        UserRole.medico,
        '/medico/cartelera/42',
        'Volver a novedades',
        '/medico/cartelera',
      ),
    ]) {
      testWidgets('${role.name} en $path lleva a $destination', (tester) async {
        final container = await _pumpDetail(tester, role, path);

        expect(find.byTooltip(tooltip), findsOneWidget);
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();

        expect(locationOf(container), destination);
      });
    }
  });

  group('a 320 px con Roboto y texto al doble', () {
    testWidgets('el detalle sin enlace de volver no desborda', (tester) async {
      await _pumpDetail(
        tester,
        UserRole.socio,
        '/socio/cartelera/42?desde=cartelera',
        width: 320,
        scale: 2,
      );

      expect(find.text('Campaña de vacunación'), findsOneWidget);
      expect(find.text('Volver a novedades'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
