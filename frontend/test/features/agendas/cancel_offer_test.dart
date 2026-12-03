import 'package:agenda_medica/features/agendas/models/cancel_offer.dart';
import 'package:agenda_medica/features/agendas/models/schedule_entry.dart';
import 'package:agenda_medica/features/agenda/models/available_number.dart';
import 'package:agenda_medica/features/consultorios/models/clinic.dart';
import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:flutter_test/flutter_test.dart';

/// [hour]:[minute] de Uruguay (UTC-3, sin horario de verano) como instante.
DateTime _uy(int hour, int minute) =>
    DateTime.utc(2026, 10, 26, hour + 3, minute);

/// Una consulta del 26/10/2026 que empieza a las 10:00 de Uruguay.
ScheduleEntry _entry({String status = 'AGENDADA', bool? cancelable}) =>
    ScheduleEntry(
      appointmentId: 9100,
      member: const ScheduleMember(
        ci: '90000046',
        firstName: 'Ana',
        lastName: 'Fernández',
      ),
      doctor: const DoctorRef(id: 4, firstName: 'Carla', lastName: 'Méndez'),
      specialty: const Specialty(
        id: 1,
        name: 'Medicina General',
        requiresReferral: false,
      ),
      date: DateTime.utc(2026, 10, 26),
      startMinutes: 600,
      endMinutes: 620,
      clinic: const Clinic(
        id: 1,
        name: 'Consultorio 3',
        location: 'Planta baja',
      ),
      status: status,
      arrivedAt: null,
      cancelable: cancelable,
    );

void main() {
  group('una consulta agendada que todavía no empezó', () {
    test('con el campo ausente se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(), _uy(8, 0)), isTrue);
    });

    test('con cancelable en verdadero se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(cancelable: true), _uy(8, 0)), isTrue);
    });

    test('con cancelable en falso no se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(cancelable: false), _uy(8, 0)), isFalse);
    });

    test('no copia el plazo: a una hora del inicio y con el campo ausente '
        'se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(), _uy(9, 0)), isTrue);
    });
  });

  group('una consulta agendada que ya empezó', () {
    test('con el campo ausente no se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(), _uy(10, 30)), isFalse);
    });

    test('con cancelable en verdadero prevalece lo que calcula el cliente', () {
      expect(canOfferCancel(_entry(cancelable: true), _uy(10, 30)), isFalse);
    });

    test('con cancelable en falso tampoco', () {
      expect(canOfferCancel(_entry(cancelable: false), _uy(10, 30)), isFalse);
    });

    test('al día siguiente de la consulta tampoco', () {
      expect(canOfferCancel(_entry(), DateTime.utc(2026, 10, 27, 12)), isFalse);
    });
  });

  group('límite del reloj', () {
    test('justo en el instante de inicio no se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(), _uy(10, 0)), isFalse);
    });

    test('un minuto antes del inicio sí se ofrece Cancelar', () {
      expect(canOfferCancel(_entry(), _uy(9, 59)), isTrue);
    });

    test('un minuto después del inicio no', () {
      expect(canOfferCancel(_entry(), _uy(10, 1)), isFalse);
    });

    test('la hora es la de Uruguay: 10:00 de Uruguay son las 13:00 UTC', () {
      expect(
        canOfferCancel(_entry(), DateTime.utc(2026, 10, 26, 12, 59)),
        isTrue,
      );
      expect(
        canOfferCancel(_entry(), DateTime.utc(2026, 10, 26, 13, 0)),
        isFalse,
      );
    });

    test('un reloj en hora local del dispositivo da lo mismo', () {
      final local = DateTime.utc(2026, 10, 26, 12, 59).toLocal();

      expect(canOfferCancel(_entry(), local), isTrue);
    });
  });

  group('los estados que no son AGENDADA nunca ofrecen Cancelar', () {
    for (final status in const [
      'ATENDIDA',
      'NO_ATENDIDA',
      'NO_ASISTIO',
      'NO_SE_PRESENTO',
      'CANCELADA_SOCIO',
      'CANCELADA_INSTITUCION',
    ]) {
      for (final cancelable in const <bool?>[null, true, false]) {
        test('$status con cancelable $cancelable', () {
          for (final now in [_uy(8, 0), _uy(10, 30)]) {
            expect(
              canOfferCancel(
                _entry(status: status, cancelable: cancelable),
                now,
              ),
              isFalse,
            );
          }
        });
      }
    }
  });
}
