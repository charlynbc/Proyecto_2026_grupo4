import 'dart:io';
import 'dart:typed_data';

import 'package:agenda_medica/features/auth/models/access_type.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/auth/repositories/api_auth_repository.dart';
import 'package:agenda_medica/features/auth/repositories/auth_errors.dart';
import 'package:agenda_medica/features/auth/repositories/auth_repository.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _baseUrl = 'http://localhost:8080';

/// Backend simulado: el login deja la cookie de renovación, el refresh la
/// exige y el logout responde según [logoutStatus] (`null`: sin red).
class _AuthAdapter implements HttpClientAdapter {
  int? logoutStatus = 204;

  /// El header `Cookie` de cada refresh recibido (`null`: llegó sin cookie).
  final refreshCookies = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    switch (options.path) {
      case '/api/auth/login':
        return _session();
      case '/api/auth/refresh':
        final cookie = options.headers['cookie'] as String?;
        refreshCookies.add(cookie);
        return cookie == null ? ResponseBody.fromString('', 401) : _session();
      default:
        final status = logoutStatus;
        if (status == null) {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'sin red',
          );
        }
        // Sin Set-Cookie a propósito: la limpieza es del cliente.
        return ResponseBody.fromString('', status);
    }
  }

  ResponseBody _session() => ResponseBody.fromString(
    '{"token": "jwt", "role": "SOCIO"}',
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      'set-cookie': ['refresh_token=v2.abc; Path=/api/auth; Max-Age=604800'],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _UndeletableStorage extends FileStorage {
  _UndeletableStorage(super.dir);

  @override
  Future<void> deleteAll(List<String> keys) async =>
      throw const FileSystemException('no se puede borrar');
}

void main() {
  late Directory directory;
  late _AuthAdapter adapter;
  late ProviderContainer container;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('cookies_test');
    adapter = _AuthAdapter();
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
    directory.deleteSync(recursive: true);
  });

  /// Un repositorio con su propio jar sobre [directory]: crear otro equivale a
  /// cerrar la app y volver a abrirla.
  ApiAuthRepository openApp({Storage? storage}) {
    final dio = Dio(BaseOptions(baseUrl: _baseUrl))
      ..httpClientAdapter = adapter
      ..interceptors.add(
        CookieManager(
          PersistCookieJar(storage: storage ?? FileStorage(directory.path)),
        ),
      );
    return ApiAuthRepository(dio, container.read(sessionProvider.notifier));
  }

  Future<List<Cookie>> storedCookies() =>
      PersistCookieJar(storage: FileStorage(directory.path))
          .loadForRequest(Uri.parse('$_baseUrl/api/auth/refresh'));

  Future<ApiAuthRepository> loggedInApp({Storage? storage}) async {
    final repository = openApp(storage: storage);
    await repository.login(
      ci: '12345672',
      password: 'secreta',
      access: AccessType.socio,
    );
    expect(await storedCookies(), isNotEmpty);
    return repository;
  }

  SessionStatus status() => container.read(sessionProvider).status;

  test('logout sin red borra la cookie y la sesión en memoria', () async {
    final repository = await loggedInApp();
    adapter.logoutStatus = null;

    await expectLater(repository.logout(), throwsA(isA<AuthException>()));

    expect(await storedCookies(), isEmpty);
    expect(status(), SessionStatus.unauthenticated);
  });

  test('logout con un 500 borra la cookie', () async {
    final repository = await loggedInApp();
    adapter.logoutStatus = 500;

    await expectLater(repository.logout(), throwsA(isA<AuthException>()));

    expect(await storedCookies(), isEmpty);
  });

  test('logout con 204 borra la cookie', () async {
    final repository = await loggedInApp();

    await repository.logout();

    expect(await storedCookies(), isEmpty);
    expect(status(), SessionStatus.unauthenticated);
  });

  test('tras un logout sin red, el refresh al reabrir la app no manda la '
      'cookie vieja', () async {
    final repository = await loggedInApp();
    adapter.logoutStatus = null;
    await expectLater(repository.logout(), throwsA(isA<AuthException>()));

    await expectLater(openApp().refresh(), throwsA(isA<AuthException>()));

    expect(adapter.refreshCookies, [null]);
    expect(status(), SessionStatus.unauthenticated);
  });

  test(
    'sin jar de cookies en Dart, como en la web, el logout no falla',
    () async {
      final dio = Dio(BaseOptions(baseUrl: _baseUrl))
        ..httpClientAdapter = adapter;
      final session = container.read(sessionProvider.notifier)
        ..setAuthenticated(accessToken: 'jwt', role: UserRole.socio);

      await ApiAuthRepository(dio, session).logout();

      expect(status(), SessionStatus.unauthenticated);
    },
  );

  test('si falla el borrado de la cookie, el cierre sigue y se informa el '
      'error del logout', () async {
    final repository = await loggedInApp(
      storage: _UndeletableStorage(directory.path),
    );
    adapter.logoutStatus = null;

    await expectLater(
      repository.logout(),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          kNoConnectionMessage,
        ),
      ),
    );

    expect(status(), SessionStatus.unauthenticated);
  });
}
