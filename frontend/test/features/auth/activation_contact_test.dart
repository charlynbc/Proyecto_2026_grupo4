import 'package:agenda_medica/features/auth/models/activation_contact.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ActivationContact.tryParse', () {
    test('lee los tres datos de contacto', () {
      final contact = ActivationContact.tryParse({
        'telefono1': '099111222',
        'telefono2': '098333444',
        'direccion': 'Av. Italia 1234',
      });

      expect(contact, isNotNull);
      expect(contact!.phone1, '099111222');
      expect(contact.phone2, '098333444');
      expect(contact.address, 'Av. Italia 1234');
    });

    test('telefono2 y direccion pueden ser null o faltar', () {
      final withNulls = ActivationContact.tryParse({
        'telefono1': '099111222',
        'telefono2': null,
        'direccion': null,
      });
      final missing = ActivationContact.tryParse({'telefono1': '099111222'});

      for (final contact in [withNulls, missing]) {
        expect(contact!.phone1, '099111222');
        expect(contact.phone2, isNull);
        expect(contact.address, isNull);
      }
    });

    test('un cuerpo que no es un mapa con telefono1 es null', () {
      expect(ActivationContact.tryParse(null), isNull);
      expect(ActivationContact.tryParse(''), isNull);
      expect(ActivationContact.tryParse('texto'), isNull);
      expect(ActivationContact.tryParse([1, 2]), isNull);
      expect(ActivationContact.tryParse(<String, dynamic>{}), isNull);
      expect(ActivationContact.tryParse({'telefono1': 5}), isNull);
      expect(ActivationContact.tryParse({'direccion': 'Calle 1'}), isNull);
    });

    test('un telefono2 o una direccion que no son texto se ignoran', () {
      final contact = ActivationContact.tryParse({
        'telefono1': '099111222',
        'telefono2': 12,
        'direccion': true,
      });

      expect(contact!.phone2, isNull);
      expect(contact.address, isNull);
    });
  });
}
