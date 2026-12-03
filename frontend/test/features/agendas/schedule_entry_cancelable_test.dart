import 'package:agenda_medica/features/agendas/models/schedule_entry.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json({Object? cancelable = _absent}) => {
  'consultaId': 9001,
  'socio': {'ci': '45678911', 'nombre': 'Lucía', 'apellido': 'Fernández'},
  'medico': {'id': 17, 'nombre': 'Marta', 'apellido': 'Rodríguez'},
  'especialidad': {'id': 3, 'nombre': 'Cardiología', 'requierePase': true},
  'fecha': '2026-10-20',
  'horaInicio': '09:20',
  'horaFin': '09:40',
  'consultorio': {'id': 5, 'nombre': 'Consultorio 5', 'ubicacion': 'Piso 2'},
  'estado': 'AGENDADA',
  'llegadaEn': null,
  if (cancelable != _absent) 'cancelable': cancelable,
};

const Object _absent = Object();

void main() {
  group('ScheduleEntry.fromJson y cancelable', () {
    test('con el campo ausente (un servidor que no lo manda) es null', () {
      expect(ScheduleEntry.fromJson(_json()).cancelable, isNull);
    });

    test('con el campo en verdadero es true', () {
      expect(ScheduleEntry.fromJson(_json(cancelable: true)).cancelable, true);
    });

    test('con el campo en falso es false', () {
      expect(
        ScheduleEntry.fromJson(_json(cancelable: false)).cancelable,
        false,
      );
    });

    test('con el campo en null es null', () {
      expect(
        ScheduleEntry.fromJson(_json(cancelable: null)).cancelable,
        isNull,
      );
    });
  });
}
