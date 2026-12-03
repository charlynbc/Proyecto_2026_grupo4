import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'appointment_statistics_fixtures.dart';

final _malformed = anyOf(isA<FormatException>(), isA<TypeError>());

void main() {
  test('sin agruparPor ni items, groups y groupedBy son null', () {
    final result = AppointmentStatistics.fromJson(contractBody());

    expect(result.groupedBy, isNull);
    expect(result.groups, isNull);
  });

  test('los valores de la API de cada agrupación van en mayúsculas', () {
    expect(AppointmentGrouping.specialty.apiValue, 'ESPECIALIDAD');
    expect(AppointmentGrouping.doctor.apiValue, 'MEDICO');
    expect(AppointmentGrouping.clinic.apiValue, 'CONSULTORIO');
    expect(AppointmentGrouping.date.apiValue, 'FECHA');
  });

  test('ESPECIALIDAD con un item: id 3, Cardiologia y los siete estados', () {
    final result = AppointmentStatistics.fromJson(
      groupedBody('ESPECIALIDAD', [groupItemBody(id: 3, name: 'Cardiologia')]),
    );

    expect(result.groupedBy, AppointmentGrouping.specialty);
    final group = result.groups!.single;
    expect(group.id, 3);
    expect(group.name, 'Cardiologia');
    expect(group.lastName, isNull);
    expect(group.location, isNull);
    expect(group.date, isNull);
    expect(
      [for (final key in statusKeys) group.counts[key]],
      [10, 30, 4, 1, 3, 1, 1],
    );
    expect(group.counts, hasLength(7));
    expect(group.total, 50);
  });

  test('los datos de arriba no cambian con agruparPor', () {
    final result = AppointmentStatistics.fromJson(
      groupedBody('ESPECIALIDAD', [groupItemBody(id: 3, name: 'Cardiologia')]),
    );

    expect(result.total, 200);
    expect(result.counts['ATENDIDA'], 110);
    expect(result.percentageText, '10 %');
  });

  test('MEDICO lee el apellido y deja ubicación y fecha en null', () {
    final result = AppointmentStatistics.fromJson(
      groupedBody('MEDICO', [
        groupItemBody(id: 9, name: 'Carla', lastName: 'Méndez'),
      ]),
    );

    expect(result.groupedBy, AppointmentGrouping.doctor);
    final group = result.groups!.single;
    expect(group.id, 9);
    expect(group.name, 'Carla');
    expect(group.lastName, 'Méndez');
    expect(group.location, isNull);
    expect(group.date, isNull);
  });

  test('CONSULTORIO lee la ubicación', () {
    final result = AppointmentStatistics.fromJson(
      groupedBody('CONSULTORIO', [
        groupItemBody(id: 4, name: 'Consultorio 3', location: 'Planta baja'),
      ]),
    );

    expect(result.groupedBy, AppointmentGrouping.clinic);
    final group = result.groups!.single;
    expect(group.name, 'Consultorio 3');
    expect(group.location, 'Planta baja');
    expect(group.lastName, isNull);
    expect(group.date, isNull);
  });

  test(
    'FECHA lee la fecha como clave de día UTC y deja id y nombre en null',
    () {
      final result = AppointmentStatistics.fromJson(
        groupedBody('FECHA', [groupItemBody(date: '2026-10-05')]),
      );

      expect(result.groupedBy, AppointmentGrouping.date);
      final group = result.groups!.single;
      expect(group.date, DateTime.utc(2026, 10, 5));
      expect(group.id, isNull);
      expect(group.name, isNull);
    },
  );

  test('items vacío es una lista vacía y no null', () {
    final result = AppointmentStatistics.fromJson(groupedBody('MEDICO', []));

    expect(result.groupedBy, AppointmentGrouping.doctor);
    expect(result.groups, isNotNull);
    expect(result.groups, isEmpty);
  });

  test('conserva el orden de los items del servidor', () {
    final result = AppointmentStatistics.fromJson(
      groupedBody('ESPECIALIDAD', [
        groupItemBody(id: 1, name: 'Medicina General', total: 80),
        groupItemBody(id: 3, name: 'Cardiologia'),
      ]),
    );

    expect(
      [for (final g in result.groups!) g.name],
      ['Medicina General', 'Cardiologia'],
    );
  });

  test('el total del item es el del servidor aunque no sume', () {
    final result = AppointmentStatistics.fromJson(
      groupedBody('ESPECIALIDAD', [
        groupItemBody(id: 3, name: 'Cardiologia', total: 51),
      ]),
    );

    expect(result.groups!.single.total, 51);
  });

  group('respuestas mal formadas', () {
    test('un item con seis estados', () {
      final item = groupItemBody(id: 3, name: 'Cardiologia');
      (item['estados'] as Map<String, dynamic>).remove('NO_SE_PRESENTO');

      expect(
        () =>
            AppointmentStatistics.fromJson(groupedBody('ESPECIALIDAD', [item])),
        throwsA(_malformed),
      );
    });

    test('un item con un estado desconocido', () {
      final item = groupItemBody(id: 3, name: 'Cardiologia');
      (item['estados'] as Map<String, dynamic>)
        ..remove('NO_SE_PRESENTO')
        ..['REPROGRAMADA'] = 1;

      expect(
        () =>
            AppointmentStatistics.fromJson(groupedBody('ESPECIALIDAD', [item])),
        throwsA(_malformed),
      );
    });

    test('un item sin total', () {
      final item = groupItemBody(id: 3, name: 'Cardiologia')..remove('total');

      expect(
        () =>
            AppointmentStatistics.fromJson(groupedBody('ESPECIALIDAD', [item])),
        throwsA(_malformed),
      );
    });

    test('un item con la fecha mal formada', () {
      expect(
        () => AppointmentStatistics.fromJson(
          groupedBody('FECHA', [groupItemBody(date: '05/10/2026')]),
        ),
        throwsA(_malformed),
      );
    });

    test('items sin agruparPor', () {
      final body = groupedBody('MEDICO', [groupItemBody(id: 9, name: 'Carla')])
        ..remove('agruparPor');

      expect(() => AppointmentStatistics.fromJson(body), throwsA(_malformed));
    });

    test('un agruparPor desconocido', () {
      expect(
        () => AppointmentStatistics.fromJson(
          groupedBody('SEMANA', [groupItemBody(id: 3, name: 'x')]),
        ),
        throwsA(_malformed),
      );
    });
  });
}
