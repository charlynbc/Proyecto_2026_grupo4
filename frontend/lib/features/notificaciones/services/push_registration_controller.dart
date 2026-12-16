import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;

import '../repositories/device_repository.dart';
import 'push_notification_service.dart';

/// Mantiene registrado en el servidor el token push del dispositivo mientras
/// hay un socio con la sesión abierta (RNF-23, contrato filas 33 y 73).
///
/// - [start]: al iniciar sesión, pide el token y lo registra; si Firebase lo
///   renueva, lo registra de nuevo.
/// - [deactivate]: antes de cerrar sesión, da de baja el último token y después
///   borra el token de Firebase, haya funcionado o no la baja. Con un timeout
///   corto y sin propagar errores: cerrar sesión nunca depende de él.
/// - [deleteToken]: borra el token de Firebase sin llamar a la API; para cuando
///   la app queda sin sesión por otro camino.
/// - [stop]: deja de seguir las renovaciones (sin llamar a la API).
///
/// Nunca propaga un error: un push que falla no puede romper la sesión.
class PushRegistrationController {
  PushRegistrationController({
    required this._service,
    required this._devices,
    this._deactivateTimeout = const Duration(seconds: 3),
  });

  final PushNotificationService _service;
  final Future<DeviceRepository> Function() _devices;
  final Duration _deactivateTimeout;

  String? _token;
  StreamSubscription<String>? _refreshes;

  /// Cambia con cada [start] y [stop]: un registro que quedó esperando de una
  /// corrida anterior se descarta en vez de registrar con una sesión ajena.
  int _run = 0;

  /// Los borrados del token que están en curso: [start] los espera.
  Future<void>? _deletion;

  Future<void> start() async {
    final run = ++_run;
    await _cancelRefreshes();
    // Pedir el token antes de que termine un borrado daría el que se está por
    // borrar, y el socio quedaría sin avisos.
    await _deletion;
    if (run != _run) return;
    final token = await _service.requestToken();
    if (token == null || run != _run) return;
    _refreshes = _service.tokenRefreshes.listen(
      (newToken) => unawaited(_register(newToken, run)),
    );
    await _register(token, run);
  }

  Future<void> deactivate() {
    final token = _token;
    stop();
    // Se anota antes de la baja: un [start] que llegue mientras tanto también
    // tiene que esperar al borrado que viene después.
    return _trackDeletion(_unregisterAndDelete(token));
  }

  Future<void> deleteToken() {
    stop();
    return _trackDeletion(_service.deleteToken());
  }

  Future<void> _trackDeletion(Future<void> deletion) {
    final previous = _deletion;
    return _deletion = previous == null
        ? deletion
        : Future.wait([previous, deletion]);
  }

  Future<void> _unregisterAndDelete(String? token) async {
    if (token != null) await _unregister(token);
    await _service.deleteToken();
  }

  Future<void> _unregister(String token) async {
    try {
      await (() async {
        final devices = await _devices();
        await devices.deactivate(token);
      })().timeout(_deactivateTimeout);
    } catch (e) {
      debugPrint('No se pudo dar de baja el dispositivo push: $e');
    }
  }

  void stop() {
    _run++;
    _token = null;
    final refreshes = _refreshes;
    _refreshes = null;
    unawaited(refreshes?.cancel());
  }

  Future<void> _register(String token, int run) async {
    if (run != _run) return;
    _token = token;
    try {
      final devices = await _devices();
      if (run != _run) return;
      await devices.register(token);
    } catch (e) {
      debugPrint('No se pudo registrar el dispositivo push: $e');
    }
  }

  Future<void> _cancelRefreshes() async {
    final refreshes = _refreshes;
    _refreshes = null;
    await refreshes?.cancel();
  }
}
