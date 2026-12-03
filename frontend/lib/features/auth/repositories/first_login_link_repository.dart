import '../models/activation_contact.dart';

/// Comprobar el enlace de primer ingreso antes de pedir los datos (contrato,
/// fila 63). Va aparte de `FirstLoginRepository` porque es una consulta que
/// no cambia nada.
abstract class FirstLoginLinkRepository {
  /// Pregunta si el enlace del correo todavía sirve. Es de solo lectura: no
  /// consume el enlace y se puede repetir. Lanza
  /// `InvalidActivationLinkException` si el enlace ya no sirve, sin decir por
  /// qué; cualquier otra falla es una `AuthException`.
  ///
  /// Si el enlace sirve, devuelve los datos de contacto guardados para
  /// precargar el formulario, o `null` si el servidor no los mandó (un
  /// servidor viejo responde 200 sin cuerpo).
  Future<ActivationContact?> validateLink({required String token});
}
