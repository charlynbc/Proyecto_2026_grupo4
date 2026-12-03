import 'activation_contact.dart';

/// Resultado de comprobar un enlace del correo al abrirlo. Solo distingue lo
/// que importa a la pantalla: si ya no sirve o si hay que mostrar el
/// formulario. Un fallo al comprobar (sin conexión, 401, 500, respuesta
/// rara) es [LinkCheck.valid]: no bloquea, y si el enlace era inválido el
/// aviso aparece al guardar.
///
/// En el enlace de primer ingreso, un enlace válido puede traer además los
/// datos de contacto guardados ([contact]) para precargar el formulario.
class LinkCheck {
  const LinkCheck.valid({this.contact}) : invalidMessage = null;

  const LinkCheck.invalid(String message)
    : invalidMessage = message,
      contact = null;

  /// El mensaje del enlace inválido, o `null` si hay que mostrar el
  /// formulario.
  final String? invalidMessage;

  /// Los datos de contacto guardados, solo en el enlace de primer ingreso y
  /// solo si el servidor los mandó.
  final ActivationContact? contact;

  bool get isInvalid => invalidMessage != null;
}
