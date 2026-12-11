import 'dart:async';

import 'package:agenda_medica/features/auth/models/access_type.dart';
import 'package:agenda_medica/features/auth/models/activation_contact.dart';
import 'package:agenda_medica/features/auth/providers/first_login_link_check_provider.dart';
import 'package:agenda_medica/features/auth/providers/first_login_link_repository_provider.dart';
import 'package:agenda_medica/features/auth/repositories/auth_repository.dart';
import 'package:agenda_medica/features/auth/repositories/fake_first_login_repository.dart';
import 'package:agenda_medica/features/auth/repositories/first_login_link_repository.dart';
import 'package:agenda_medica/features/auth/repositories/first_login_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/first_error_view.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/load_roboto.dart';

class _ActivationLinkError extends InvalidActivationLinkException {
  const _ActivationLinkError();

  @override
  String get message =>
      'El servidor no acepta este enlace para activar la cuenta.';
}

void _expectInvalidActivationNotice() {
  expect(find.text('Este enlace ya no sirve'), findsOneWidget);
  expect(
    find.text('El servidor no acepta este enlace para activar la cuenta.'),
    findsOneWidget,
  );
  expect(
    find.text('Podés pedir un enlace nuevo con tu cédula.'),
    findsOneWidget,
  );
  expect(
    find.text('Si el problema sigue, comunicate con la institución.'),
    findsOneWidget,
  );
  expect(
    find.textContaining(
      RegExp(r'venci[oó]|se us[oó]|reemplaz', caseSensitive: false),
    ),
    findsNothing,
  );
}

/// El validador de enlace con el que se abre la pantalla: rechaza los mismos
/// tokens que el falso y devuelve [contact] (por defecto nada, como un
/// servidor que responde 200 sin cuerpo).
class _LinkStub implements FirstLoginLinkRepository {
  _LinkStub(this.contact);

  final ActivationContact? contact;

  @override
  Future<ActivationContact?> validateLink({required String token}) async {
    if (token == FakeFirstLoginRepository.expiredToken ||
        token == FakeFirstLoginRepository.usedToken ||
        token.isEmpty) {
      throw const InvalidActivationLinkException();
    }
    return contact;
  }
}

const _savedContact = ActivationContact(
  phone1: '099111222',
  phone2: '098333444',
  address: 'Av. Italia 1234',
);

/// Una activación que queda en curso: la pantalla sigue a la vista.
class _PendingFirstLogin implements FirstLoginRepository {
  int activateCalls = 0;

  @override
  Future<void> requestLink({
    required String ci,
    required AccessType access,
  }) async {}

  @override
  Future<AccessType> activate({
    required String token,
    required String address,
    required String phone1,
    String? phone2,
    required String password,
  }) {
    activateCalls++;
    return Completer<AccessType>().future;
  }
}

Finder get _fields => find.byType(TextFormField);

/// El texto que tiene el campo número [index] (0 dirección, 1 teléfono 1, 2
/// teléfono 2).
String _textOf(WidgetTester tester, int index) => tester
    .widget<EditableText>(
      find.descendant(
        of: _fields.at(index),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;
Finder get _activate => find.widgetWithText(FilledButton, 'Activar cuenta');

Future<ProviderContainer> _openActivation(
  WidgetTester tester, {
  RecordingFirstLoginRepository? repo,
  String token = 'abc123',
  ActivationContact? contact,
}) async {
  final container = await pumpApp(
    tester,
    firstLogin: repo,
    overrides: [
      firstLoginLinkRepositoryProvider.overrideWith(
        (ref) async => _LinkStub(contact),
      ),
    ],
  );
  await goTo(tester, container, '/primer-ingreso?token=$token');
  return container;
}

Future<void> _fill(
  WidgetTester tester, {
  String address = 'Av. 18 de Julio 1234',
  String phone1 = '099123456',
  String phone2 = '',
  String password = 'claveSegura1',
  String confirm = 'claveSegura1',
}) async {
  await tester.enterText(_fields.at(0), address);
  await tester.enterText(_fields.at(1), phone1);
  await tester.enterText(_fields.at(2), phone2);
  await tester.enterText(_fields.at(3), password);
  await tester.enterText(_fields.at(4), confirm);
}

void main() {
  setUpAll(loadRoboto);

  group('activación de la cuenta', () {
    testWidgets('pide dirección, teléfono 1, contraseña y confirmación; el '
        'correo no se edita', (tester) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo);

      // Dirección, teléfono 1, teléfono 2, contraseña y confirmación: ningún
      // campo de correo.
      expect(_fields, findsNWidgets(5));
      expect(find.textContaining('no se puede cambiar'), findsOneWidget);

      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(find.text('Ingresá tu dirección.'), findsOneWidget);
      expect(find.text('Ingresá un teléfono.'), findsOneWidget);
      expect(find.text('Elegí una contraseña.'), findsOneWidget);
      expect(find.text('Repetí la contraseña.'), findsOneWidget);
      expect(repo.activations, isEmpty);
    });

    testWidgets('la contraseña necesita al menos 8 caracteres', (tester) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo);

      await _fill(tester, password: 'corta12', confirm: 'corta12');
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(
        find.text('La contraseña tiene que tener al menos 8 caracteres.'),
        findsOneWidget,
      );
      expect(repo.activations, isEmpty);
    });

    testWidgets('la confirmación tiene que coincidir', (tester) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo);

      await _fill(tester, confirm: 'otraClave123');
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(
        find.text('Las contraseñas no coinciden. Escribilas de nuevo.'),
        findsOneWidget,
      );
      expect(repo.activations, isEmpty);
    });

    testWidgets('el teléfono 2 es opcional: sin él se activa y vuelve al '
        'login con aviso', (tester) async {
      final repo = RecordingFirstLoginRepository();
      final container = await _openActivation(tester, repo: repo);

      await _fill(tester);
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(repo.activations, [
        {
          'token': 'abc123',
          'address': 'Av. 18 de Julio 1234',
          'phone1': '099123456',
          'phone2': null,
          'password': 'claveSegura1',
        },
      ]);
      expect(locationOf(container), '/login?acceso=socio&activada=1');
      expect(find.text('Tu cuenta quedó activa'), findsOneWidget);
    });

    testWidgets('con teléfono 2 lo envía', (tester) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo);

      await _fill(tester, phone2: '24001234');
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(repo.activations.single['phone2'], '24001234');
    });

    testWidgets('enlace vencido o ya usado: explica y ofrece pedir otro', (
      tester,
    ) async {
      final container = await _openActivation(
        tester,
        repo: RecordingFirstLoginRepository(
          activateError: const _ActivationLinkError(),
        ),
      );

      await _fill(tester);
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      _expectInvalidActivationNotice();
      expect(_fields, findsNothing);
      expect(_activate, findsNothing);

      await tester.tap(find.text('Pedir un enlace nuevo'));
      await tester.pumpAndSettle();
      expect(locationOf(container), '/primer-ingreso/solicitar');
    });

    testWidgets(
      'con el repository falso, el token "usado" da enlace inválido',
      (tester) async {
        // La validación al abrir ya rechaza el enlace: el aviso aparece sin
        // llenar el formulario, que ni siquiera se muestra.
        final container = await _openActivation(
          tester,
          token: FakeFirstLoginRepository.usedToken,
        );

        expect(_fields, findsNothing);
        expect(_activate, findsNothing);
        expect(find.text('Este enlace ya no sirve'), findsOneWidget);

        await tester.tap(find.text('Pedir un enlace nuevo'));
        await tester.pumpAndSettle();
        expect(locationOf(container), '/primer-ingreso/solicitar');
      },
    );

    testWidgets(
      'aviso al guardar primer ingreso a 320 px con Roboto no desborda',
      (tester) async {
        final repo = RecordingFirstLoginRepository(
          activateError: const _ActivationLinkError(),
        );
        final container = await _openActivation(tester, repo: repo);
        await _fill(tester);
        tester.view.physicalSize = const Size(320, 640);
        await tester.pumpAndSettle();
        await tester.ensureVisible(_activate);
        await tester.tap(_activate);
        await tester.pumpAndSettle();

        expect(tester.view.physicalSize, const Size(320, 640));
        expect(repo.activations, hasLength(1));
        _expectInvalidActivationNotice();
        expect(_fields, findsNothing);
        expect(_activate, findsNothing);
        expect(find.text('Pedir un enlace nuevo'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Pedir un enlace nuevo'));
        await tester.tap(find.text('Pedir un enlace nuevo'));
        await tester.pumpAndSettle();
        expect(locationOf(container), '/primer-ingreso/solicitar');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('al activar sin mensaje muestra el fallback y ambas ayudas', (
      tester,
    ) async {
      final repo = RecordingFirstLoginRepository(
        activateError: const InvalidActivationLinkException(),
      );
      final container = await _openActivation(tester, repo: repo);

      await _fill(tester);
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(repo.activations, hasLength(1));
      expect(find.text('Este enlace ya no sirve'), findsOneWidget);
      expect(
        find.text(
          'El enlace ya no es válido. Pedí uno nuevo desde la pantalla de ingreso.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Podés pedir un enlace nuevo con tu cédula.'),
        findsOneWidget,
      );
      expect(
        find.text('Si el problema sigue, comunicate con la institución.'),
        findsOneWidget,
      );
      expect(_fields, findsNothing);
      expect(_activate, findsNothing);
      final newLink = find.widgetWithText(
        FilledButton,
        'Pedir un enlace nuevo',
      );
      expect(newLink, findsOneWidget);
      await tester.tap(newLink);
      await tester.pumpAndSettle();
      expect(locationOf(container), '/primer-ingreso/solicitar');
    });

    testWidgets('otro error se muestra con su mensaje y deja reintentar', (
      tester,
    ) async {
      await _openActivation(
        tester,
        repo: RecordingFirstLoginRepository(
          activateError: const AuthException('No hay conexión.'),
        ),
      );

      await _fill(tester);
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(find.text('No hay conexión.'), findsOneWidget);
      expect(_activate, findsOneWidget);
    });
  });

  group('datos precargados', () {
    testWidgets('los tres campos vienen completos y se pueden editar', (
      tester,
    ) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo, contact: _savedContact);

      expect(_textOf(tester, 0), 'Av. Italia 1234');
      expect(_textOf(tester, 1), '099111222');
      expect(_textOf(tester, 2), '098333444');

      await tester.enterText(_fields.at(0), 'Calle Nueva 55');
      await tester.enterText(_fields.at(3), 'claveSegura1');
      await tester.enterText(_fields.at(4), 'claveSegura1');
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(repo.activations, [
        {
          'token': 'abc123',
          'address': 'Calle Nueva 55',
          'phone1': '099111222',
          'phone2': '098333444',
          'password': 'claveSegura1',
        },
      ]);
    });

    testWidgets('sin datos (servidor viejo) el formulario queda vacío', (
      tester,
    ) async {
      await _openActivation(tester);

      expect(_textOf(tester, 0), isEmpty);
      expect(_textOf(tester, 1), isEmpty);
      expect(_textOf(tester, 2), isEmpty);
    });

    testWidgets('con teléfono 2 y dirección nulos solo viene el teléfono 1', (
      tester,
    ) async {
      await _openActivation(
        tester,
        contact: const ActivationContact(
          phone1: '099111222',
          phone2: null,
          address: null,
        ),
      );

      expect(_textOf(tester, 0), isEmpty);
      expect(_textOf(tester, 1), '099111222');
      expect(_textOf(tester, 2), isEmpty);
    });

    testWidgets('con los campos precargados siguen las mismas validaciones', (
      tester,
    ) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo, contact: _savedContact);

      await tester.enterText(_fields.at(0), '   ');
      await tester.enterText(_fields.at(1), '');
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(find.text('Ingresá tu dirección.'), findsOneWidget);
      expect(find.text('Ingresá un teléfono.'), findsOneWidget);
      expect(find.text('Elegí una contraseña.'), findsOneWidget);
      expect(repo.activations, isEmpty);
    });

    testWidgets('si vacía el teléfono 2 precargado, activar lo manda null', (
      tester,
    ) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo, contact: _savedContact);

      await tester.enterText(_fields.at(2), '');
      // Tocar el botón sin contraseña reconstruye la pantalla: el teléfono 2
      // vaciado no se vuelve a llenar.
      await tester.tap(_activate);
      await tester.pumpAndSettle();
      expect(_textOf(tester, 2), isEmpty);

      await tester.enterText(_fields.at(3), 'claveSegura1');
      await tester.enterText(_fields.at(4), 'claveSegura1');
      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expect(repo.activations.single['phone2'], isNull);
      expect(repo.activations.single['phone1'], '099111222');
      expect(repo.activations.single['address'], 'Av. Italia 1234');
    });

    testWidgets('una nueva validación del enlace no pisa lo ya escrito', (
      tester,
    ) async {
      final container = await _openActivation(tester, contact: _savedContact);
      await tester.enterText(_fields.at(0), 'Mi dirección nueva');
      await tester.enterText(_fields.at(1), '091555666');

      container.invalidate(firstLoginLinkCheckProvider('abc123'));
      await tester.pumpAndSettle();

      expect(_textOf(tester, 0), 'Mi dirección nueva');
      expect(_textOf(tester, 1), '091555666');
      expect(_textOf(tester, 2), '098333444');
    });
  });

  group('pedir el enlace', () {
    test('el aviso de pedido enviado está en voseo y con tildes', () {
      expect(
        kFirstLoginRequestedMessage,
        'Si tu cédula está registrada, te enviamos un correo electrónico con '
        'las instrucciones.',
      );
    });

    testWidgets('muestra siempre el mismo mensaje y envía cédula y acceso', (
      tester,
    ) async {
      final repo = RecordingFirstLoginRepository();
      final container = await pumpApp(tester, firstLogin: repo);
      await goTo(
        tester,
        container,
        '/primer-ingreso/solicitar?acceso=empleado',
      );

      await tester.enterText(_fields.first, '12345672');
      await tester.tap(find.widgetWithText(FilledButton, 'Continuar'));
      await tester.pumpAndSettle();

      expect(find.text(kFirstLoginRequestedMessage), findsOneWidget);
      expect(repo.requests.single.ci, '12345672');
      expect(repo.requests.single.access, AccessType.empleado);
    });

    testWidgets('valida la cédula antes de enviar', (tester) async {
      final repo = RecordingFirstLoginRepository();
      final container = await pumpApp(tester, firstLogin: repo);
      await goTo(tester, container, '/primer-ingreso/solicitar');

      await tester.enterText(_fields.first, '12345678');
      await tester.tap(find.widgetWithText(FilledButton, 'Continuar'));
      await tester.pumpAndSettle();

      expect(find.textContaining('La cédula no es válida'), findsOneWidget);
      expect(repo.requests, isEmpty);
      expect(find.text(kFirstLoginRequestedMessage), findsNothing);
    });

    testWidgets('en Android no ofrece el acceso de empleados', (tester) async {
      final container = await pumpApp(tester, employeeAccess: false);
      await goTo(
        tester,
        container,
        '/primer-ingreso/solicitar?acceso=empleado',
      );

      expect(find.byType(SegmentedButton<AccessType>), findsNothing);
    });
  });

  group('primer error a la vista', () {
    testWidgets('con el teléfono 1 fuera de la vista, tocar Activar cuenta '
        'lleva su error a la vista', (tester) async {
      final repo = RecordingFirstLoginRepository();
      await _openActivation(tester, repo: repo);
      await _fill(tester, phone1: '');
      tester.view.physicalSize = const Size(320, 260);
      await tester.pumpAndSettle();
      await tester.ensureVisible(_activate);
      await tester.pumpAndSettle();
      expectAboveView(tester, _fields.at(1), top: 0);

      await tester.tap(_activate);
      await tester.pumpAndSettle();

      expectInView(tester, find.text('Ingresá un teléfono.'), top: 0);
      expect(repo.activations, isEmpty);
    });

    testWidgets('sin errores, tocar Activar cuenta no mueve la vista', (
      tester,
    ) async {
      final repo = _PendingFirstLogin();
      final container = await pumpApp(
        tester,
        firstLogin: repo,
        overrides: [
          firstLoginLinkRepositoryProvider.overrideWith(
            (ref) async => _LinkStub(null),
          ),
        ],
      );
      await goTo(tester, container, '/primer-ingreso?token=abc123');
      await _fill(tester);
      tester.view.physicalSize = const Size(320, 260);
      await tester.pumpAndSettle();
      await tester.ensureVisible(_activate);
      await tester.pumpAndSettle();
      final before = mainScrollOffset(tester);
      expect(before, greaterThan(0));

      await tester.tap(_activate);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.activateCalls, 1);
      expect(mainScrollOffset(tester), before);
    });
  });
}
