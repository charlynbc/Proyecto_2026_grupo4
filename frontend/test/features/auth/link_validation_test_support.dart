import 'dart:async';

import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/features/auth/providers/auth_repository_provider.dart';
import 'package:agenda_medica/features/auth/providers/first_login_link_repository_provider.dart';
import 'package:agenda_medica/features/auth/providers/first_login_repository_provider.dart';
import 'package:agenda_medica/features/auth/providers/password_recovery_link_repository_provider.dart';
import 'package:agenda_medica/features/auth/providers/password_recovery_repository_provider.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/auth/repositories/fake_auth_repository.dart';
import 'package:agenda_medica/features/auth/repositories/fake_first_login_repository.dart';
import 'package:agenda_medica/features/auth/repositories/fake_password_recovery_repository.dart';
import 'package:agenda_medica/features/auth/models/activation_contact.dart';
import 'package:agenda_medica/features/auth/repositories/first_login_link_repository.dart';
import 'package:agenda_medica/features/auth/repositories/password_recovery_link_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// Lo común de los dos validadores de enlaces de prueba: anota los tokens que
/// recibe, falla con [error] si se indica y, con [gate] puesto, espera a que
/// se complete.
abstract class RecordingLink {
  RecordingLink({this.error});

  Object? error;
  Completer<void>? gate;
  final List<String> tokens = [];

  Future<void> record(String token) async {
    tokens.add(token);
    await gate?.future;
    if (error != null) throw error!;
  }
}

/// El validador del enlace de recuperación: no devuelve nada.
class RecordingRecoveryLink extends RecordingLink
    implements PasswordRecoveryLinkRepository {
  RecordingRecoveryLink({super.error});

  @override
  Future<void> validateLink({required String token}) => record(token);
}

/// El validador del enlace de primer ingreso: devuelve [contact], que puede
/// ser `null` (un servidor que responde 200 sin cuerpo).
class RecordingFirstLoginLink extends RecordingLink
    implements FirstLoginLinkRepository {
  RecordingFirstLoginLink({super.error, this.contact});

  ActivationContact? contact;

  @override
  Future<ActivationContact?> validateLink({required String token}) async {
    await record(token);
    return contact;
  }
}

List<Override> _overrides(RecordingLink link) => [
  useFakesProvider.overrideWithValue(true),
  employeeAccessAvailableProvider.overrideWithValue(true),
  firstLoginRepositoryProvider.overrideWith(
    (ref) async => FakeFirstLoginRepository(latency: Duration.zero),
  ),
  passwordRecoveryRepositoryProvider.overrideWith(
    (ref) async => FakePasswordRecoveryRepository(latency: Duration.zero),
  ),
  // Cada flujo usa su doble; el otro queda con uno que no falla ni anota nada
  // que le importe a la prueba.
  passwordRecoveryLinkRepositoryProvider.overrideWith(
    (ref) async =>
        link is RecordingRecoveryLink ? link : RecordingRecoveryLink(),
  ),
  firstLoginLinkRepositoryProvider.overrideWith(
    (ref) async =>
        link is RecordingFirstLoginLink ? link : RecordingFirstLoginLink(),
  ),
];

/// Monta la app completa (router real) con [link] como validador de los dos
/// enlaces. `pumpApp` no acepta estos providers y no se edita, por eso este
/// helper vive acá.
Future<ProviderContainer> pumpLinkApp(
  WidgetTester tester, {
  required RecordingLink link,
  Size size = const Size(900, 1800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      ..._overrides(link),
      authRepositoryProvider.overrideWith(
        (ref) async => FakeAuthRepository(
          ref.read(sessionProvider.notifier),
          latency: Duration.zero,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) =>
            MaterialApp.router(routerConfig: ref.watch(goRouterProvider)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Monta una sola pantalla, sin router, para mirar la carga y el caso sin
/// token sin pasar por el guard. Un solo `pump`: la pantalla puede quedar con
/// un indicador animado.
Future<void> pumpLinkScreen(
  WidgetTester tester,
  Widget screen, {
  required RecordingLink link,
  Size size = const Size(900, 1800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(link),
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pump();
}
