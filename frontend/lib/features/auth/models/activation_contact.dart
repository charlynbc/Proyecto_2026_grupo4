/// Los datos de contacto que el administrador cargó para la cuenta, que el
/// servidor devuelve al validar el enlace de primer ingreso para precargar el
/// formulario de activación.
class ActivationContact {
  const ActivationContact({
    required this.phone1,
    required this.phone2,
    required this.address,
  });

  final String phone1;

  /// `null` si la cuenta no tiene teléfono 2.
  final String? phone2;

  /// `null` si la cuenta no tiene dirección.
  final String? address;

  /// Lee la respuesta de validar el enlace con tolerancia: un servidor viejo
  /// responde 200 sin cuerpo, y un cuerpo que no es un mapa con `telefono1`
  /// en texto no sirve para precargar, así que da `null`. Un `telefono2` o una
  /// `direccion` que no son texto se ignoran.
  static ActivationContact? tryParse(Object? json) {
    if (json is! Map) return null;
    final phone1 = json['telefono1'];
    if (phone1 is! String) return null;
    final phone2 = json['telefono2'];
    final address = json['direccion'];
    return ActivationContact(
      phone1: phone1,
      phone2: phone2 is String ? phone2 : null,
      address: address is String ? address : null,
    );
  }
}
