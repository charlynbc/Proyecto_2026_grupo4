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
      expect(canCancelOffer(_entry(), _uy(8, 0)), CancelOffer.cancel);
    });

    test('con cancelable en verdadero se ofrece Cancelar', () {
      expect(
        canCancelOffer(_entry(cancelable: true), _uy(8, 0)),
        CancelOffer.cancel,
      );
    });

    test('con cancelable en falso se muestra Fuera de plazo', () {
      expect(
        canCancelOffer(_entry(cancelable: false), _uy(8, 0)),
        CancelOffer.outsideWindow,
      );
    });

    test('no copia el plazo: a una hora del inicio y con el campo ausente '
        'se ofrece Cancelar', () {
      expect(canCancelOffer(_entry(), _uy(9, 0)), CancelOffer.cancel);
    });
  });

  group('una consulta agendada que ya empezó', () {
    test('con el campo ausente se muestra Ya empezó', () {
      expect(canCancelOffer(_entry(), _uy(10, 30)), CancelOffer.started);
    });

    test('con cancelable en verdadero prevalece lo que calcula el cliente', () {
      expect(
        canCancelOffer(_entry(cancelable: true), _uy(10, 30)),
        CancelOffer.started,
      );
    });

    test('con cancelable en falso también se muestra Ya empezó', () {
      expect(
        canCancelOffer(_entry(cancelable: false), _uy(10, 30)),
        CancelOffer.started,
      );
    });

    test('al día siguiente de la consulta también', () {
      expect(
        canCancelOffer(_entry(), DateTime.utc(2026, 10, 27, 12)),
        CancelOffer.started,
      );
    });
  });

  group('límite del reloj', () {
    test('justo en el instante de inicio no se ofrece Cancelar', () {
      expect(canCancelOffer(_entry(), _uy(10, 0)), CancelOffer.started);
    });

    test('un minuto antes del inicio sí se ofrece Cancelar', () {
      expect(canCancelOffer(_entry(), _uy(9, 59)), CancelOffer.cancel);
    });

    test('un minuto después del inicio ya empezó', () {
      expect(canCancelOffer(_entry(), _uy(10, 1)), CancelOffer.started);
    });

    test('la hora es la de Uruguay: 10:00 de Uruguay son las 13:00 UTC', () {
      expect(
        canCancelOffer(_entry(), DateTime.utc(2026, 10, 26, 12, 59)),
        CancelOffer.cancel,
      );
      expect(
        canCancelOffer(_entry(), DateTime.utc(2026, 10, 26, 13, 0)),
        CancelOffer.started,
      );
    });

    test('un reloj en hora local del dispositivo da lo mismo', () {
      final local = DateTime.utc(2026, 10, 26, 12, 59).toLocal();

      expect(canCancelOffer(_entry(), local), CancelOffer.cancel);
    });
  });

  group('los estados que no son AGENDADA no cambian', () {
    for (final status in const [
      'ATENDIDA',
      'NO_ATENDIDA',
      'NO_ASISTIO',
      'NO_SE_PRESENTO',
      'CANCELADA_SOCIO',
      'CANCELADA_INSTITUCION',
    ]) {
      for (final cancelable in const <bool?>[null, true, false]) {
        test('$status con cancelable $cancelable no ofrece nada', () {
          for (final now in [_uy(8, 0), _uy(10, 30)]) {
            expect(
              canCancelOffer(
                _entry(status: status, cancelable: cancelable),
                now,
              ),
              CancelOffer.none,
            );
          }
        });
      }
    }
  });
}
