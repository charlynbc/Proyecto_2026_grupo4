import 'package:agenda_medica/features/agenda/models/available_number.dart';
import 'package:agenda_medica/features/agendas/models/schedule_entry.dart';
import 'package:agenda_medica/features/agendas/models/schedule_filters.dart';
import 'package:agenda_medica/features/agendas/repositories/fake_schedule_repository.dart';
import 'package:agenda_medica/features/consultorios/models/clinic.dart';
import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:flutter_test/flutter_test.dart';

/// [hour]:[minute] de Uruguay (UTC-3, sin horario de verano) como instante.
DateTime _at(int hour, int minute) =>
    DateTime.utc(2026, 11, 17, hour + 3, minute);

ScheduleEntry _entry(int id, int startMinutes, {String status = 'AGENDADA'}) =>
    ScheduleEntry(
      appointmentId: id,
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
      date: DateTime.utc(2026, 11, 17),
      startMinutes: startMinutes,
      endMinutes: startMinutes + 20,
      clinic: const Clinic(
        id: 1,
        name: 'Consultorio 3',
        location: 'Planta baja',
      ),
      status: status,
      arrivedAt: null,
    );

Future<Map<int, ScheduleEntry>> _search(
  FakeScheduleRepository repository,
) async {
  final page = await repository.search(const ScheduleFilters(date: null));
  return {for (final entry in page.items) entry.appointmentId: entry};
}

void main() {
  group('el Fake con reloj manda cancelable como el servidor', () {
    test(
      'a las 10:00 con ahora 08:00 (justo dos horas) es cancelable',
      () async {
        final repository = FakeScheduleRepository(
          latency: Duration.zero,
          entries: [_entry(1, 600)],
          clock: () => _at(8, 0),
        );

        expect((await _search(repository))[1]!.cancelable, true);
      },
    );

    test('a las 10:00 con ahora 08:01 ya no es cancelable', () async {
      final repository = FakeScheduleRepository(
        latency: Duration.zero,
        entries: [_entry(1, 600)],
        clock: () => _at(8, 1),
      );

      expect((await _search(repository))[1]!.cancelable, false);
    });

    test('una consulta que ya empezó no es cancelable', () async {
      final repository = FakeScheduleRepository(
        latency: Duration.zero,
        entries: [_entry(1, 600)],
        clock: () => _at(10, 30),
      );

      expect((await _search(repository))[1]!.cancelable, false);
    });

    test('un estado que no es AGENDADA nunca es cancelable', () async {
      final repository = FakeScheduleRepository(
        latency: Duration.zero,
        entries: [_entry(1, 840, status: 'ATENDIDA')],
        clock: () => _at(8, 0),
      );

      expect((await _search(repository))[1]!.cancelable, false);
    });

    test('se calcula con el reloj de cada pedido', () async {
      var now = _at(7, 0);
      final repository = FakeScheduleRepository(
        latency: Duration.zero,
        entries: [_entry(1, 600)],
        clock: () => now,
      );

      expect((await _search(repository))[1]!.cancelable, true);
      now = _at(9, 0);
      expect((await _search(repository))[1]!.cancelable, false);
    });

    test(
      'sin reloj no manda el campo (los datos fijos de las pruebas)',
      () async {
        final repository = FakeScheduleRepository(
          latency: Duration.zero,
          entries: [_entry(1, 600)],
        );

        expect((await _search(repository))[1]!.cancelable, isNull);
      },
    );
  });

  group('las consultas relativas al reloj', () {
    test('a las 19:30 la 9001 (dentro de 1 hora) no es cancelable y la 9004 '
        '(dentro de 3 horas) sí', () async {
      final repository = FakeScheduleRepository.relativeTo(
        latency: Duration.zero,
        clock: () => _at(19, 30),
      );

      final entries = await _search(repository);

      expect(entries[9001]!.startTime, '20:30');
      expect(entries[9001]!.cancelable, false);
      expect(entries[9004]!.startTime, '22:30');
      expect(entries[9004]!.cancelable, true);
    });

    test('las demás consultas de ejemplo no son cancelables', () async {
      final repository = FakeScheduleRepository.relativeTo(
        latency: Duration.zero,
        clock: () => _at(19, 30),
      );

      final entries = await _search(repository);

      for (final id in [9002, 9003, 9005]) {
        expect(entries[id]!.cancelable, false, reason: 'consulta $id');
      }
    });
  });
}
