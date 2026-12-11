import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/network/api_exception.dart';
import 'package:agenda_medica/core/theme/app_theme.dart';
import 'package:agenda_medica/features/auth/models/access_type.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/auth_repository_provider.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/auth/repositories/auth_repository.dart';
import 'package:agenda_medica/features/auth/widgets/logout_button.dart';
import 'package:agenda_medica/features/historia_clinica/models/medical_history_entry.dart';
import 'package:agenda_medica/features/historia_clinica/models/medical_history_query.dart';
import 'package:agenda_medica/features/historia_clinica/providers/medical_history_filters_controller.dart';
import 'package:agenda_medica/features/historia_clinica/providers/medical_history_provider.dart';
import 'package:agenda_medica/features/historia_clinica/providers/medical_history_repository_provider.dart';
import 'package:agenda_medica/features/historia_clinica/repositories/fake_medical_history_repository.dart';
import 'package:agenda_medica/features/historia_clinica/repositories/medical_history_repository.dart';
import 'package:agenda_medica/features/historia_clinica/screens/medical_history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_lifecycle.dart';
import '../../helpers/load_roboto.dart';

class _RecordingAuthRepository implements AuthRepository {
  int logoutCalls = 0;

  @override
  Future<void> login({
    required String ci,
    required String password,
    required AccessType access,
  }) async {
    throw StateError('Estos tests no deben iniciar sesión.');
  }

  @override
  Future<void> refresh() async {
    throw const AuthException();
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
  }
}

Future<void> _settleLogout(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
}

class _TestSession extends SessionNotifier {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.authenticated,
    accessToken: 'prueba-pantalla',
    role: UserRole.socio,
  );
}

/// Registra consultas y delega los resultados al fake propio de RF-12.
class _RecordingRepository implements MedicalHistoryRepository {
  final fake = FakeMedicalHistoryRepository(latency: Duration.zero);
  final List<MedicalHistoryQuery> queries = [];
  Future<List<MedicalHistoryEntry>> Function(MedicalHistoryQuery)? response;

  @override
  Future<List<MedicalHistoryEntry>> list(MedicalHistoryQuery query) {
    queries.add(query);
    final answer = response;
    return answer == null ? fake.list(query) : answer(query);
  }

  @override
  Future<MedicalHistoryEntry> get(int id) => fake.get(id);
}

Future<void> _pump(
  WidgetTester tester,
  _RecordingRepository repository, {
  Size size = const Size(1100, 900),
  bool settle = true,
  AuthRepository? auth,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      useFakesProvider.overrideWithValue(true),
      sessionProvider.overrideWith(_TestSession.new),
      medicalHistoryRepositoryProvider.overrideWith((ref) async => repository),
      if (auth != null)
        authRepositoryProvider.overrideWith((ref) async => auth),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: appTheme,
        locale: const Locale('es', 'UY'),
        supportedLocales: const [Locale('es', 'UY')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const MedicalHistoryScreen(),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
}

Finder _card(int id) => find.byKey(ValueKey('medical-history-entry-$id'));

void _expectCards(List<int> ids) {
  for (final id in [10, 11, 12, 13]) {
    expect(_card(id), ids.contains(id) ? findsOneWidget : findsNothing);
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String key, String label) async {
  await _tap(tester, find.byKey(ValueKey(key)));
  // Flutter envuelve cada opción abierta en Semantics(menuItem) y coloca
  // dentro un InkWell si está habilitada. El botón cerrado no tiene ese rol.
  final menuItem = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.role == SemanticsRole.menuItem,
    ),
  );
  expect(menuItem, findsOneWidget, reason: 'Opción "$label" del selector $key');
  final item = find.descendant(
    of: menuItem,
    matching: find.byWidgetPredicate((widget) => widget is DropdownMenuItem),
  );
  final expectedValue = tester.widget<DropdownMenuItem<dynamic>>(item).value;
  final option = find
      .descendant(of: menuItem, matching: find.byType(InkWell))
      .hitTestable();
  expect(option, findsOneWidget);
  await tester.tap(option);
  // Procesa el pop y el inicio de la animación inversa antes de esperar reposo.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
  expect(
    menuItem,
    findsNothing,
    reason: 'La opción elegida debe cerrar su menú',
  );
  final field = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byWidgetPredicate(
      (widget) => widget is DropdownButtonFormField,
    ),
  );
  expect(
    tester.state<FormFieldState<dynamic>>(field).value,
    expectedValue,
    reason: 'El selector $key debe conservar el valor de "$label"',
  );
  expect(
    find
        .descendant(of: find.byKey(ValueKey(key)), matching: find.text(label))
        .hitTestable(),
    findsOneWidget,
    reason: 'El selector $key debe mostrar la selección "$label"',
  );
}

Future<void> _apply(WidgetTester tester) =>
    _tap(tester, find.widgetWithText(FilledButton, 'Aplicar filtros'));

void main() {
  testWidgets(
    'muestra las cuatro atenciones con sus datos y fecha descendente',
    (tester) async {
      await _pump(tester, _RecordingRepository());

      _expectCards([12, 10, 11, 13]);
      const expected = {
        12: [
          '02/10/2026',
          'Diego Viera',
          'Cardiología',
          'Control cardiovascular',
        ],
        10: ['24/09/2026', 'Diego Viera', 'Cardiología', 'gripe'],
        11: ['10/09/2026', 'Laura Pérez', 'Traumatología', 'Dolor lumbar'],
        13: [
          '20/08/2026',
          'Ana Silva',
          'Dermatología',
          'Reposo mencionado en afección',
        ],
      };
      for (final entry in expected.entries) {
        for (final text in entry.value) {
          expect(
            find.descendant(
              of: _card(entry.key),
              matching: find.textContaining(text),
            ),
            findsOneWidget,
          );
        }
      }
      expect(
        tester.getTopLeft(_card(12)).dy,
        lessThan(tester.getTopLeft(_card(10)).dy),
      );
      expect(
        tester.getTopLeft(_card(10)).dy,
        lessThan(tester.getTopLeft(_card(11)).dy),
      );
      expect(
        tester.getTopLeft(_card(11)).dy,
        lessThan(tester.getTopLeft(_card(13)).dy),
      );
    },
  );

  testWidgets('aplica rango de fechas inclusivo', (tester) async {
    final repository = _RecordingRepository();
    await _pump(tester, repository);

    await tester.enterText(
      find.byKey(const Key('medical-history-from')),
      '10/09/2026',
    );
    await tester.enterText(
      find.byKey(const Key('medical-history-to')),
      '24/09/2026',
    );
    await _apply(tester);

    expect(repository.queries.last.from, DateTime.utc(2026, 9, 10));
    expect(repository.queries.last.to, DateTime.utc(2026, 9, 24));
    _expectCards([10, 11]);
  });

  testWidgets('filtra por especialidad usando el ID propio del fake', (
    tester,
  ) async {
    final repository = _RecordingRepository();
    await _pump(tester, repository);

    await _select(tester, 'medical-history-specialty', 'Traumatología');
    await _apply(tester);

    expect(repository.queries.last.specialtyId, 5);
    _expectCards([11]);
  });

  testWidgets(
    'al cambiar el filtro muestra el indicador y no la lista anterior',
    (tester) async {
      final repository = _RecordingRepository();
      await _pump(tester, repository);
      _expectCards([12, 10, 11, 13]);

      await _select(tester, 'medical-history-specialty', 'Cardiología');
      final pending = Completer<List<MedicalHistoryEntry>>();
      repository.response = (query) => pending.future;
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Aplicar filtros'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Aplicar filtros'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      _expectCards([]);
      expect(repository.queries.last.specialtyId, 3);

      final filteredFuture = repository.fake.list(repository.queries.last);
      await tester.pump(const Duration(milliseconds: 1));
      pending.complete(await filteredFuture);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );

      expect(find.byType(CircularProgressIndicator), findsNothing);
      _expectCards([12, 10]);
    },
  );

  testWidgets('al desmontar la pantalla se descarta el listado', (
    tester,
  ) async {
    final repository = _RecordingRepository();
    final container = ProviderContainer(
      overrides: [
        useFakesProvider.overrideWithValue(true),
        sessionProvider.overrideWith(_TestSession.new),
        medicalHistoryRepositoryProvider.overrideWith(
          (ref) async => repository,
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: appTheme,
          locale: const Locale('es', 'UY'),
          supportedLocales: const [Locale('es', 'UY')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const MedicalHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    _expectCards([12, 10, 11, 13]);
    expect(container.exists(medicalHistoryProvider), isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox.shrink()),
      ),
    );
    await tester.pump();

    expect(find.byType(MedicalHistoryScreen), findsNothing);
    expect(container.exists(medicalHistoryProvider), isFalse);
  });

  testWidgets('filtra por médico elegido por nombre', (tester) async {
    final repository = _RecordingRepository();
    await _pump(tester, repository);

    await _select(tester, 'medical-history-doctor', 'Diego Viera');
    await _apply(tester);

    expect(repository.queries.last.doctorId, 4);
    _expectCards([12, 10]);
  });

  testWidgets('busca texto exclusivamente en el tratamiento', (tester) async {
    final repository = _RecordingRepository();
    await _pump(tester, repository);

    await tester.enterText(
      find.byKey(const Key('medical-history-text')),
      'reposo',
    );
    await _apply(tester);

    expect(repository.queries.last.text, 'reposo');
    _expectCards([12, 11]);
  });

  testWidgets(
    'cambia el orden y limpiar restaura filtros y fecha descendente',
    (tester) async {
      final repository = _RecordingRepository();
      await _pump(tester, repository);
      await _select(tester, 'medical-history-specialty', 'Cardiología');
      await _select(tester, 'medical-history-doctor', 'Diego Viera');
      await tester.enterText(
        find.byKey(const Key('medical-history-from')),
        '01/09/2026',
      );
      await tester.enterText(
        find.byKey(const Key('medical-history-to')),
        '02/10/2026',
      );
      await tester.enterText(
        find.byKey(const Key('medical-history-text')),
        'reposo',
      );
      await _apply(tester);
      _expectCards([12]);

      await _select(tester, 'medical-history-order', 'Especialidad');
      await _tap(tester, find.byKey(const Key('medical-history-direction')));
      await _apply(tester);

      expect(repository.queries.last.order, MedicalHistoryOrder.specialty);
      expect(
        repository.queries.last.direction,
        MedicalHistoryDirection.ascending,
      );
      expect(repository.queries.last.specialtyId, 3);
      expect(repository.queries.last.text, 'reposo');

      await _tap(tester, find.widgetWithText(OutlinedButton, 'Limpiar'));

      final query = repository.queries.last;
      expect(query.from, isNull);
      expect(query.to, isNull);
      expect(query.specialtyId, isNull);
      expect(query.doctorId, isNull);
      expect(query.text ?? '', isEmpty);
      expect(query.order, MedicalHistoryOrder.date);
      expect(query.direction, MedicalHistoryDirection.descending);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('medical-history-text')),
            )
            .controller!
            .text,
        isEmpty,
      );
      _expectCards([12, 10, 11, 13]);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MedicalHistoryScreen)),
      );
      final applied = container.read(medicalHistoryFiltersProvider);
      expect(applied.from, isNull);
      expect(applied.to, isNull);
      expect(applied.specialtyId, isNull);
      expect(applied.doctorId, isNull);
      expect(applied.text, isNull);
      expect(applied.order, MedicalHistoryOrder.date);
      expect(applied.direction, MedicalHistoryDirection.descending);

      for (final entry in const {
        'medical-history-specialty': 'Todas',
        'medical-history-doctor': 'Todos',
        'medical-history-order': 'Fecha',
        'medical-history-direction': 'Descendente',
      }.entries) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey(entry.key)),
            matching: find.text(entry.value),
          ),
          findsOneWidget,
        );
      }
      expect(
        tester
            .state<FormFieldState<int>>(
              find.descendant(
                of: find.byKey(const Key('medical-history-specialty')),
                matching: find.byType(DropdownButtonFormField<int>),
              ),
            )
            .value,
        isNull,
      );
      expect(
        tester
            .state<FormFieldState<int>>(
              find.descendant(
                of: find.byKey(const Key('medical-history-doctor')),
                matching: find.byType(DropdownButtonFormField<int>),
              ),
            )
            .value,
        isNull,
      );
    },
  );

  testWidgets('rango invertido muestra validación y no consulta de nuevo', (
    tester,
  ) async {
    final repository = _RecordingRepository();
    await _pump(tester, repository);
    final initialCalls = repository.queries.length;

    await tester.enterText(
      find.byKey(const Key('medical-history-from')),
      '02/10/2026',
    );
    await tester.enterText(
      find.byKey(const Key('medical-history-to')),
      '01/09/2026',
    );
    await _apply(tester);

    expect(
      find.text('La fecha "Desde" no puede ser posterior a la fecha "Hasta".'),
      findsOneWidget,
    );
    expect(repository.queries, hasLength(initialCalls));
    _expectCards([12, 10, 11, 13]);
  });

  testWidgets('muestra carga mientras las atenciones están pendientes', (
    tester,
  ) async {
    final repository = _RecordingRepository();
    final pending = Completer<List<MedicalHistoryEntry>>();
    repository.response = (_) => pending.future;
    await _pump(tester, repository, settle: false);

    expect(find.byType(CircularProgressIndicator), findsWidgets);
    _expectCards([]);

    // pump() sin duración solo procesa microtareas: no ejecuta el timer de
    // Future.delayed(Duration.zero). Hay que avanzar explícitamente el reloj.
    final entriesFuture = repository.fake.list(const MedicalHistoryQuery());
    await tester.pump(const Duration(milliseconds: 1));
    final entries = await entriesFuture;
    pending.complete(entries);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    _expectCards([12, 10, 11, 13]);
  });

  testWidgets('muestra error de carga y permite reintentar', (tester) async {
    final repository = _RecordingRepository();
    await _pump(tester, repository);
    repository.response = (query) async {
      if (query.text == 'reposo') {
        throw const ApiException('No pudimos cargar las atenciones de prueba.');
      }
      return repository.fake.list(query);
    };
    await tester.enterText(
      find.byKey(const Key('medical-history-text')),
      'reposo',
    );
    await _apply(tester);

    expect(
      find.text('No pudimos cargar las atenciones de prueba.'),
      findsOneWidget,
    );
    final failedCalls = repository.queries.length;
    repository.response = null;
    await _tap(tester, find.text('Reintentar').last);

    expect(repository.queries.length, greaterThan(failedCalls));
    _expectCards([12, 11]);
    expect(
      find.text('No pudimos cargar las atenciones de prueba.'),
      findsNothing,
    );
  });

  testWidgets('muestra un mensaje cuando la lista está vacía', (tester) async {
    final repository = _RecordingRepository();
    repository.response = (_) async => <MedicalHistoryEntry>[];
    await _pump(tester, repository);

    _expectCards([]);
    expect(find.textContaining('No hay atenciones'), findsOneWidget);
  });

  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    testWidgets(
      'controles accesibles sin desbordes en ${size.width.toInt()} px',
      (tester) async {
        await _pump(tester, _RecordingRepository(), size: size);

        expect(tester.takeException(), isNull);
        for (final key in [
          'medical-history-from',
          'medical-history-to',
          'medical-history-specialty',
          'medical-history-doctor',
          'medical-history-text',
          'medical-history-order',
          'medical-history-direction',
        ]) {
          final control = find.byKey(ValueKey(key));
          expect(control, findsOneWidget);
          await tester.ensureVisible(control);
          await tester.pumpAndSettle();
          expect(control.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tester.ensureVisible(_card(13));
        await tester.pumpAndSettle();
        expect(_card(13).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  group('sentido del orden como botón', () {
    setUpAll(loadRoboto);
    final direction = find.byKey(const Key('medical-history-direction'));

    testWidgets('arranca en Descendente y alterna al instante', (tester) async {
      final repository = _RecordingRepository();
      await _pump(tester, repository);

      expect(find.text('Sentido'), findsNothing);
      expect(
        find.descendant(of: direction, matching: find.text('Descendente')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: direction,
          matching: find.byIcon(Icons.arrow_downward),
        ),
        findsOneWidget,
      );

      await _tap(tester, direction);

      expect(
        find.descendant(of: direction, matching: find.text('Ascendente')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: direction,
          matching: find.byIcon(Icons.arrow_upward),
        ),
        findsOneWidget,
      );
      // Se aplica al instante, sin "Aplicar filtros".
      expect(
        repository.queries.last.direction,
        MedicalHistoryDirection.ascending,
      );

      await _tap(tester, direction);
      expect(
        find.descendant(of: direction, matching: find.text('Descendente')),
        findsOneWidget,
      );
      expect(
        repository.queries.last.direction,
        MedicalHistoryDirection.descending,
      );
    });

    // Filtro aplicado: especialidad Cardiología. Sin aplicar: el texto
    // "reposo" y la fecha desde 01/09/2026.
    Future<_RecordingRepository> pumpWithPending(WidgetTester tester) async {
      final repository = _RecordingRepository();
      await _pump(tester, repository);
      await _select(tester, 'medical-history-specialty', 'Cardiología');
      await _apply(tester);
      expect(repository.queries.last.specialtyId, 3);
      await tester.enterText(
        find.byKey(const Key('medical-history-text')),
        'reposo',
      );
      await tester.enterText(
        find.byKey(const Key('medical-history-from')),
        '01/09/2026',
      );
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('cambiar el orden pide al instante con lo ya aplicado', (
      tester,
    ) async {
      final repository = await pumpWithPending(tester);
      final before = repository.queries.length;

      await _select(tester, 'medical-history-order', 'Especialidad');

      expect(repository.queries.length, before + 1);
      expect(repository.queries.last.order, MedicalHistoryOrder.specialty);
      expect(repository.queries.last.specialtyId, 3);
      expect(repository.queries.last.text ?? '', isEmpty);
      expect(repository.queries.last.from, isNull);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('medical-history-text')),
            )
            .controller!
            .text,
        'reposo',
      );
      expect(find.text('01/09/2026'), findsOneWidget);
    });

    testWidgets('tocar el sentido pide al instante con lo ya aplicado', (
      tester,
    ) async {
      final repository = await pumpWithPending(tester);
      final before = repository.queries.length;

      await _tap(tester, direction);

      expect(repository.queries.length, before + 1);
      expect(
        repository.queries.last.direction,
        MedicalHistoryDirection.ascending,
      );
      expect(repository.queries.last.specialtyId, 3);
      expect(repository.queries.last.text ?? '', isEmpty);
      expect(repository.queries.last.from, isNull);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('medical-history-text')),
            )
            .controller!
            .text,
        'reposo',
      );
    });

    testWidgets('Limpiar vuelve a fecha descendente', (tester) async {
      final repository = await pumpWithPending(tester);
      await _select(tester, 'medical-history-order', 'Especialidad');
      await _tap(tester, direction);
      expect(
        repository.queries.last.direction,
        MedicalHistoryDirection.ascending,
      );

      await _tap(tester, find.widgetWithText(OutlinedButton, 'Limpiar'));

      expect(repository.queries.last.order, MedicalHistoryOrder.date);
      expect(
        repository.queries.last.direction,
        MedicalHistoryDirection.descending,
      );
      expect(repository.queries.last.specialtyId, isNull);
    });

    testWidgets('a 320 px se ve completo y no desborda', (tester) async {
      await _pump(tester, _RecordingRepository(), size: const Size(320, 640));

      await tester.ensureVisible(direction);
      await tester.pumpAndSettle();

      expect(find.text('Descendente'), findsOneWidget);
      expect(
        tester.getRect(find.text('Descendente')).right,
        lessThanOrEqualTo(320),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('RF-03', () {
    setUpAll(loadRoboto);

    testWidgets('muestra un único LogoutButton y tooltip Cerrar sesión', (
      tester,
    ) async {
      final auth = _RecordingAuthRepository();
      await _pump(tester, _RecordingRepository(), auth: auth);

      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(find.byType(LogoutButton), findsOneWidget);
      expect(find.byTooltip('Cerrar sesión'), findsOneWidget);
      expect(auth.logoutCalls, 0);
    });

    testWidgets('ubica LogoutButton en el AppBar y conserva el título', (
      tester,
    ) async {
      await _pump(
        tester,
        _RecordingRepository(),
        auth: _RecordingAuthRepository(),
      );

      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(find.byType(LogoutButton), findsOneWidget);
      final appBar = find.byType(AppBar);
      expect(appBar, findsOneWidget);
      expect(
        find.descendant(of: appBar, matching: find.byType(LogoutButton)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.text('Mi historia clínica')),
        findsOneWidget,
      );
    });

    testWidgets('Cancelar cierra el diálogo sin llamar a logout', (
      tester,
    ) async {
      final auth = _RecordingAuthRepository();
      await _pump(tester, _RecordingRepository(), auth: auth);

      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(find.byType(LogoutButton), findsOneWidget);
      final logout = find.byTooltip('Cerrar sesión');
      expect(logout, findsOneWidget);
      expect(auth.logoutCalls, 0);
      await tester.tap(logout);
      await _settleLogout(tester);

      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(
          of: dialog,
          matching: find.text('¿Confirmás que querés cerrar la sesión?'),
        ),
        findsOneWidget,
      );
      final cancel = find.descendant(
        of: dialog,
        matching: find.widgetWithText(TextButton, 'Cancelar'),
      );
      final confirm = find.descendant(
        of: dialog,
        matching: find.widgetWithText(FilledButton, 'Cerrar sesión'),
      );
      expect(cancel, findsOneWidget);
      expect(confirm, findsOneWidget);
      expect(auth.logoutCalls, 0);

      await tester.tap(cancel);
      await _settleLogout(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(auth.logoutCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Confirmar llama a logout exactamente una vez', (tester) async {
      final auth = _RecordingAuthRepository();
      await _pump(tester, _RecordingRepository(), auth: auth);

      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(find.byType(LogoutButton), findsOneWidget);
      final logout = find.byTooltip('Cerrar sesión');
      expect(logout, findsOneWidget);
      await tester.tap(logout);
      await _settleLogout(tester);

      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      final confirm = find.descendant(
        of: dialog,
        matching: find.widgetWithText(FilledButton, 'Cerrar sesión'),
      );
      expect(confirm, findsOneWidget);
      expect(auth.logoutCalls, 0);
      await tester.tap(confirm);
      await _settleLogout(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(auth.logoutCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a 320 px con Roboto muestra título y ambos accesos sin desbordes',
      (tester) async {
        await _pump(
          tester,
          _RecordingRepository(),
          auth: _RecordingAuthRepository(),
          size: const Size(320, 800),
        );

        expect(find.byType(MedicalHistoryScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(find.byType(LogoutButton), findsOneWidget);
        final logout = find.byTooltip('Cerrar sesión');
        final account = find.byTooltip('Mi cuenta');
        expect(logout, findsOneWidget);
        expect(account, findsOneWidget);
        expect(logout.hitTestable(), findsOneWidget);
        expect(account.hitTestable(), findsOneWidget);
        final title = find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Mi historia clínica'),
        );
        expect(title, findsOneWidget);
        expect(title.hitTestable(), findsOneWidget);
        expect(tester.view.physicalSize, const Size(320, 800));
        expect(tester.view.devicePixelRatio, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('un solo aviso de error entre la lista y las opciones', () {
    const offline = kApiNoConnectionMessage;
    const optionsHelp = 'No se pudieron cargar las opciones';
    const specialtyKey = 'medical-history-specialty';
    const doctorKey = 'medical-history-doctor';

    bool enabled(WidgetTester tester, String key) =>
        tester
            .widget<DropdownButton<int>>(
              find.descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(DropdownButton<int>),
              ),
            )
            .onChanged !=
        null;

    final listRetry = find.widgetWithText(OutlinedButton, 'Reintentar');
    final optionsRetry = find.widgetWithText(TextButton, 'Reintentar');

    /// Sin conexión desde el inicio: fallan la lista y las opciones.
    Future<_RecordingRepository> pumpOffline(
      WidgetTester tester, {
      Size size = const Size(1100, 900),
      double textScale = 1,
    }) async {
      final repository = _RecordingRepository()
        ..response = (_) async => throw const ApiException(offline);
      await _pump(tester, repository, size: size, textScale: textScale);
      return repository;
    }

    /// La lista carga con el filtro "reposo" y después, al volver a la app,
    /// solo fallan las opciones (piden la historia completa, sin texto).
    Future<_RecordingRepository> pumpOptionsFailed(
      WidgetTester tester, {
      Size size = const Size(1100, 900),
      double textScale = 1,
    }) async {
      final repository = _RecordingRepository();
      await _pump(tester, repository, size: size, textScale: textScale);
      await tester.enterText(
        find.byKey(const Key('medical-history-text')),
        'reposo',
      );
      await _apply(tester);
      _expectCards([12, 11]);
      repository.response = (query) async {
        if (query.text == null) throw const ApiException(offline);
        return repository.fake.list(query);
      };
      backgroundAndReturn(tester);
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('sin conexión hay un solo aviso y un solo Reintentar, y los '
        'desplegables quedan deshabilitados', (tester) async {
      final repository = await pumpOffline(tester);

      expect(repository.queries, hasLength(2));
      expect(find.text(offline), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(listRetry, findsOneWidget);
      expect(find.text(optionsHelp), findsNWidgets(2));
      expect(enabled(tester, specialtyKey), isFalse);
      expect(enabled(tester, doctorKey), isFalse);
    });

    testWidgets('el único Reintentar vuelve a pedir la lista y las opciones', (
      tester,
    ) async {
      final repository = await pumpOffline(tester);
      expect(repository.queries, hasLength(2));
      repository.response = null;

      await _tap(tester, listRetry.last);

      expect(repository.queries, hasLength(4));
      expect(find.text(offline), findsNothing);
      expect(find.text('Reintentar'), findsNothing);
      expect(find.text(optionsHelp), findsNothing);
      expect(enabled(tester, specialtyKey), isTrue);
      expect(enabled(tester, doctorKey), isTrue);
      _expectCards([12, 10, 11, 13]);
    });

    testWidgets(
      'si falla solo la lista hay un aviso, un Reintentar y los desplegables '
      'habilitados',
      (tester) async {
        final repository = _RecordingRepository();
        await _pump(tester, repository);
        repository.response = (query) async {
          if (query.text == 'reposo') throw const ApiException(offline);
          return repository.fake.list(query);
        };
        await tester.enterText(
          find.byKey(const Key('medical-history-text')),
          'reposo',
        );
        await _apply(tester);

        expect(find.text(offline), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(listRetry, findsOneWidget);
        expect(optionsRetry, findsNothing);
        expect(find.text(optionsHelp), findsNothing);
        expect(enabled(tester, specialtyKey), isTrue);
        expect(enabled(tester, doctorKey), isTrue);
      },
    );

    testWidgets(
      'si fallan solo las opciones no hay aviso de lista y el Reintentar '
      'chico pide solo las opciones',
      (tester) async {
        final repository = await pumpOptionsFailed(tester);

        _expectCards([12, 11]);
        expect(find.text(offline), findsNothing);
        expect(listRetry, findsNothing);
        expect(optionsRetry, findsOneWidget);
        expect(find.text(optionsHelp), findsNWidgets(2));
        expect(enabled(tester, specialtyKey), isFalse);
        expect(enabled(tester, doctorKey), isFalse);

        repository.response = null;
        final before = repository.queries.length;
        await _tap(tester, optionsRetry);

        expect(repository.queries, hasLength(before + 1));
        expect(repository.queries.last, const MedicalHistoryQuery());
        expect(find.text('Reintentar'), findsNothing);
        expect(find.text(optionsHelp), findsNothing);
        expect(enabled(tester, specialtyKey), isTrue);
        expect(enabled(tester, doctorKey), isTrue);
        _expectCards([12, 11]);
      },
    );

    testWidgets('con todo cargado no hay avisos ni Reintentar', (tester) async {
      await _pump(tester, _RecordingRepository());

      _expectCards([12, 10, 11, 13]);
      expect(find.text('Reintentar'), findsNothing);
      expect(find.text(optionsHelp), findsNothing);
      expect(enabled(tester, specialtyKey), isTrue);
      expect(enabled(tester, doctorKey), isTrue);
    });

    group('a 320 px de ancho con texto al doble (con Roboto)', () {
      setUpAll(loadRoboto);

      void expectInside(WidgetTester tester, Finder finder) {
        for (final element in finder.evaluate()) {
          final box = element.renderObject! as RenderBox;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(320));
        }
      }

      testWidgets('sin conexión el aviso y las ayudas no desbordan', (
        tester,
      ) async {
        await pumpOffline(tester, size: const Size(320, 2400), textScale: 2);

        final message = find.text(offline);
        expect(message, findsOneWidget);
        expect(MediaQuery.textScalerOf(tester.element(message)).scale(10), 20);
        expect(find.text(optionsHelp), findsNWidgets(2));
        expectInside(tester, message);
        expectInside(tester, listRetry);
        expectInside(tester, find.text(optionsHelp));
        expect(tester.takeException(), isNull);
      });

      testWidgets('con error solo en las opciones el botón chico entra', (
        tester,
      ) async {
        await pumpOptionsFailed(
          tester,
          size: const Size(320, 2400),
          textScale: 2,
        );

        expect(optionsRetry, findsOneWidget);
        expectInside(tester, optionsRetry);
        expectInside(tester, find.text(optionsHelp));
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('Reintentar después de un error con la historia ya cargada', () {
    const failure = 'No pudimos cargar las atenciones de prueba.';

    /// Carga la historia y hace fallar el pedido siguiente (el filtro
    /// "reposo"): Riverpod deja el error junto con la lista anterior.
    Future<_RecordingRepository> pumpWithFailedReload(
      WidgetTester tester, {
      Size size = const Size(1100, 900),
      double textScale = 1,
    }) async {
      final repository = _RecordingRepository();
      await _pump(tester, repository, size: size, textScale: textScale);
      _expectCards([12, 10, 11, 13]);
      repository.response = (query) async {
        if (query.text == 'reposo') throw const ApiException(failure);
        return repository.fake.list(query);
      };
      await tester.enterText(
        find.byKey(const Key('medical-history-text')),
        'reposo',
      );
      await _apply(tester);
      expect(find.text(failure), findsOneWidget);
      return repository;
    }

    testWidgets('al tocar Reintentar se ve la carga y no el aviso de error', (
      tester,
    ) async {
      final repository = await pumpWithFailedReload(tester);
      final pending = Completer<List<MedicalHistoryEntry>>();
      repository.response = (query) =>
          query.text == 'reposo' ? pending.future : repository.fake.list(query);
      final callsBefore = repository.queries.length;

      final retry = find.text('Reintentar').last;
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump();
      await tester.pump();

      expect(repository.queries.length, callsBefore + 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(failure), findsNothing);
      _expectCards([]);

      final entriesFuture = repository.fake.list(
        const MedicalHistoryQuery(text: 'reposo'),
      );
      await tester.pump(const Duration(milliseconds: 1));
      pending.complete(await entriesFuture);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(failure), findsNothing);
      _expectCards([12, 11]);
    });

    testWidgets(
      'al volver a la app con la lista cargada la conserva mientras llega la '
      'nueva',
      (tester) async {
        final repository = _RecordingRepository();
        await _pump(tester, repository);
        _expectCards([12, 10, 11, 13]);
        final pending = Completer<List<MedicalHistoryEntry>>();
        repository.response = (_) => pending.future;
        final callsBefore = repository.queries.length;

        backgroundAndReturn(tester);
        await tester.pump();
        await tester.pump();

        expect(repository.queries.length, greaterThan(callsBefore));
        expect(find.byType(CircularProgressIndicator), findsNothing);
        _expectCards([12, 10, 11, 13]);

        final entriesFuture = repository.fake.list(const MedicalHistoryQuery());
        await tester.pump(const Duration(milliseconds: 1));
        pending.complete(await entriesFuture);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();

        expect(find.byType(CircularProgressIndicator), findsNothing);
        _expectCards([12, 10, 11, 13]);
      },
    );

    group('a 320 px de ancho (con Roboto)', () {
      setUpAll(loadRoboto);

      testWidgets('con texto al doble el aviso de error no desborda', (
        tester,
      ) async {
        await pumpWithFailedReload(
          tester,
          size: const Size(320, 2400),
          textScale: 2,
        );

        final message = find.text(failure);
        await tester.ensureVisible(message);
        await tester.pumpAndSettle();
        expect(MediaQuery.textScalerOf(tester.element(message)).scale(10), 20);
        final retry = find.widgetWithText(OutlinedButton, 'Reintentar');
        expect(retry, findsOneWidget);
        for (final finder in [message, retry]) {
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(320));
        }
        expect(tester.takeException(), isNull);
      });
    });
  });
}
