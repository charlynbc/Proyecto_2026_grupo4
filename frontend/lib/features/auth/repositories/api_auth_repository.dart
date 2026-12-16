import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

import '../../../core/network/api_routes.dart';
import '../../../core/network/http_client_adapter_stub.dart'
    if (dart.library.js_interop) '../../../core/network/http_client_adapter_web.dart'
    if (dart.library.html) '../../../core/network/http_client_adapter_web.dart'
    as platform_adapter;
import '../models/access_type.dart';
import '../providers/session_provider.dart';
import 'auth_errors.dart';
import 'auth_repository.dart';

/// Implementación real de [AuthRepository] contra el backend, vía
/// [dioProvider] (ver `core/network/dio_client.dart`). El resultado de cada
/// llamada se guarda en [SessionNotifier], nunca se persiste.
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._dio, this._session);

  final Dio _dio;
  final SessionNotifier _session;

  @override
  Future<void> login({
    required String ci,
    required String password,
    required AccessType access,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiRoutes.authLogin,
        data: {
          'ci': ci,
          'password': password,
          'acceso': access.apiValue,
          // Los empleados solo pueden ingresar por la web (RNF-02).
          'plataforma': kIsWeb ? 'WEB' : 'ANDROID',
        },
      );
      _applySession(response.data);
    } on DioException catch (e) {
      _throwMapped(e);
    }
  }

  @override
  Future<void> refresh() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiRoutes.authRefresh,
      );
      _applySession(response.data);
    } on DioException catch (e) {
      _throwMapped(e);
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _dio.post<void>(ApiRoutes.authLogout);
    } on DioException catch (e) {
      _throwMapped(e);
    } finally {
      // La cookie va primero: con la sesión ya cerrada se podría ingresar de
      // nuevo, y el borrado se llevaría la cookie nueva.
      await _clearCookies();
      _session.clear();
    }
  }

  /// El cierre no depende de este borrado: si falla, se sigue igual y el error
  /// que se informa es el del logout.
  Future<void> _clearCookies() async {
    try {
      await platform_adapter.clearCookies(_dio);
    } catch (e) {
      debugPrint('No se pudieron borrar las cookies: $e');
    }
  }

  void _applySession(Map<String, dynamic>? data) {
    try {
      _session.setAuthenticatedFromResponse(data ?? const {});
    } on FormatException {
      throw const AuthException();
    }
  }

  /// Distingue credenciales inválidas del resto por el campo `code` de
  /// `{"code": "...", "message": "..."}`, nunca comparando el texto de
  /// `message`. Un `DioException` sin `response` (timeout, sin conexión)
  /// también cae acá.
  Never _throwMapped(DioException e) {
    if (apiErrorCode(e) == 'CREDENCIALES_INVALIDAS') {
      throw const InvalidCredentialsException();
    }
    throw authExceptionFrom(e);
  }
}
