import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';
import 'package:agenda_medica/features/estadisticas/consultas/repositories/fake_appointment_statistics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'appointment_statistics_fixtures.dart';

FakeAppointmentStatisticsRepository _fake() =>
    FakeAppointmentStatisticsRepository(
      latency: Duration.zero,
      clock: () => DateTime.utc(2026, 10, 14, 15),
    );

List<int> _counts(AppointmentGroup group) => [
  for (final key in statusKeys) group.counts[key]!,
];

/// Las columnas de [groups] sumadas, en el orden de [statusKeys].
List<int> _columnSums(List<AppointmentGroup> groups) => [
  for (final key in statusKeys)
    groups.fold<int>(0, (sum, group) => sum + group.counts[key]!),
];

void main() {
  test('sin agrupar no trae grupos y todo sigue igual', () async {
    final result = await _fake().statistics();

    expect(result.groupedBy, isNull);
    expect(result.groups, isNull);
    expect(result.total, 200);
  });

  test('por especialidad: cuatro grupos, de mayor a menor total', () async {
    final result = await _fake().statistics(
      grouping: AppointmentGrouping.specialty,
    );

    expect(result.groupedBy, AppointmentGrouping.specialty);
    final groups = result.groups!;
    expect(
      [for (final g in groups) g.name],
      ['Medicina General', 'Cardiología', 'Pediatría', 'Dermatología'],
    );
    expect([for (final g in groups) g.total], [80, 50, 40, 30]);
    expect(_counts(groups[0]), [16, 44, 8, 3, 6, 2, 1]);
    expect(_counts(groups[1]), [10, 30, 4, 1, 3, 1, 1]);
    expect(_counts(groups[2]), [8, 22, 5, 2, 2, 1, 0]);
    expect(_counts(groups[3]), [6, 14, 3, 2, 3, 1, 1]);
    // Solo nombre: ni apellido, ni ubicación, ni fecha.
    expect(groups.every((g) => g.lastName == null), isTrue);
    expect(groups.every((g) => g.location == null), isTrue);
    expect(groups.every((g) => g.date == null), isTrue);
    expect(groups.every((g) => g.id != null), isTrue);
  });

  test('por médico: nombre y apellido, de mayor a menor total', () async {
    final result = await _fake().statistics(
      grouping: AppointmentGrouping.doctor,
    );

    expect(result.groupedBy, AppointmentGrouping.doctor);
    final groups = result.groups!;
    expect(
      [for (final g in groups) '${g.name} ${g.lastName}'],
      ['Carla Méndez', 'Florencia Acosta', 'Esteban Silva', 'Marta Rodríguez'],
    );
    expect([for (final g in groups) g.total], [60, 52, 50, 38]);
    expect(_counts(groups[0]), [12, 33, 6, 2, 5, 1, 1]);
    expect(_counts(groups[1]), [10, 29, 5, 2, 3, 2, 1]);
    expect(_counts(groups[2]), [10, 28, 5, 2, 3, 1, 1]);
    expect(_counts(groups[3]), [8, 20, 4, 2, 3, 1, 0]);
    expect(groups.every((g) => g.location == null), isTrue);
    expect(groups.every((g) => g.date == null), isTrue);
  });

  test('por consultorio: nombre y ubicación, de mayor a menor total', () async {
    final result = await _fake().statistics(
      grouping: AppointmentGrouping.clinic,
    );

    expect(result.groupedBy, AppointmentGrouping.clinic);
    final groups = result.groups!;
    expect(
      [for (final g in groups) '${g.name} (${g.location})'],
      [
        'Consultorio 3 (Planta baja)',
        'Consultorio 7 (Piso 1)',
        'Consultorio 12 (Piso 2)',
      ],
    );
    expect([for (final g in groups) g.total], [90, 66, 44]);
    expect(_counts(groups[0]), [18, 50, 9, 4, 6, 2, 1]);
    expect(_counts(groups[1]), [13, 36, 7, 2, 5, 2, 1]);
    expect(_counts(groups[2]), [9, 24, 4, 2, 3, 1, 1]);
    expect(groups.every((g) => g.lastName == null), isTrue);
    expect(groups.every((g) => g.date == null), isTrue);
  });

  for (final grouping in [
    AppointmentGrouping.specialty,
    AppointmentGrouping.doctor,
    AppointmentGrouping.clinic,
  ]) {
    test(
      '${grouping.apiValue}: las columnas suman los estados de arriba',
      () async {
        final result = await _fake().statistics(grouping: grouping);

        expect(_columnSums(result.groups!), [40, 110, 20, 8, 14, 5, 3]);
        expect(
          [for (final key in statusKeys) result.counts[key]],
          [40, 110, 20, 8, 14, 5, 3],
        );
        expect(result.groups!.fold<int>(0, (sum, g) => sum + g.total), 200);
      },
    );

    test(
      '${grouping.apiValue}: el total de cada grupo suma sus siete estados',
      () async {
        final result = await _fake().statistics(grouping: grouping);

        for (final group in result.groups!) {
          expect(
            _counts(group).fold<int>(0, (sum, count) => sum + count),
            group.total,
          );
        }
      },
    );

    test('${grouping.apiValue}: los totales de arriba no cambian', () async {
      final plain = await _fake().statistics();
      final grouped = await _fake().statistics(grouping: grouping);

      expect(grouped.total, plain.total);
      expect(grouped.counts, plain.counts);
      expect(grouped.cancelledBySocio, 20);
      expect(grouped.percentageText, '10 %');
    });

    test('${grouping.apiValue}: con un solo día no hay grupos', () async {
      final result = await _fake().statistics(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 5),
        grouping: grouping,
      );

      expect(result.groupedBy, grouping);
      expect(result.groups, isEmpty);
      expect(result.total, 0);
    });
  }

  group('por fecha', () {
    Future<AppointmentStatistics> byDate({DateTime? from, DateTime? to}) =>
        _fake().statistics(
          from: from,
          to: to,
          grouping: AppointmentGrouping.date,
        );

    test('un grupo por día hábil del período, de a más antiguo', () async {
      final result = await byDate(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 20),
      );

      expect(result.groupedBy, AppointmentGrouping.date);
      final days = [for (final g in result.groups!) g.date!];
      // 5 al 9, 12 al 16 y 19 y 20: doce días hábiles.
      expect(days, [
        for (final d in [5, 6, 7, 8, 9, 12, 13, 14, 15, 16, 19, 20])
          DateTime.utc(2026, 10, d),
      ]);
      expect(days.every((d) => d.weekday != DateTime.saturday), isTrue);
      expect(days.every((d) => d.weekday != DateTime.sunday), isTrue);
      // Sin id ni nombre.
      expect(result.groups!.every((g) => g.id == null), isTrue);
      expect(result.groups!.every((g) => g.name == null), isTrue);
      expect(result.groups!.every((g) => g.lastName == null), isTrue);
      expect(result.groups!.every((g) => g.location == null), isTrue);
    });

    test('las columnas suman los estados de arriba', () async {
      final result = await byDate(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 20),
      );

      expect(_columnSums(result.groups!), [40, 110, 20, 8, 14, 5, 3]);
      expect(result.groups!.fold<int>(0, (sum, g) => sum + g.total), 200);
    });

    test('el reparto es entero y el resto va a los primeros días', () async {
      final result = await byDate(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 20),
      );

      // 12 días: AGENDADA 40 = 3 días de 4 y 9 de 3 (40 ~/ 12 = 3, resto 4).
      final scheduled = [for (final g in result.groups!) g.counts['AGENDADA']!];
      expect(scheduled, [4, 4, 4, 4, 3, 3, 3, 3, 3, 3, 3, 3]);
      // NO_SE_PRESENTO 3 = un día cada uno de los tres primeros.
      final missed = [
        for (final g in result.groups!) g.counts['NO_SE_PRESENTO']!,
      ];
      expect(missed, [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    });

    test('el total de cada día suma sus siete estados', () async {
      final result = await byDate(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 20),
      );

      for (final group in result.groups!) {
        expect(
          _counts(group).fold<int>(0, (sum, count) => sum + count),
          group.total,
        );
      }
    });

    test('con el mes en curso no pasa de 15 días y sigue sumando', () async {
      final result = await byDate();

      // Octubre de 2026 tiene 22 días hábiles; se muestran los primeros 15.
      expect(result.groups, hasLength(15));
      expect(result.groups!.first.date, DateTime.utc(2026, 10, 1));
      expect(result.groups!.last.date, DateTime.utc(2026, 10, 21));
      expect(_columnSums(result.groups!), [40, 110, 20, 8, 14, 5, 3]);
    });

    test('un período de un solo día no tiene grupos', () async {
      final result = await byDate(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 5),
      );

      expect(result.groupedBy, AppointmentGrouping.date);
      expect(result.groups, isEmpty);
    });

    test('dos días hábiles seguidos: dos grupos que suman todo', () async {
      final result = await byDate(
        from: DateTime.utc(2026, 10, 5),
        to: DateTime.utc(2026, 10, 6),
      );

      expect(result.groups, hasLength(2));
      expect(_columnSums(result.groups!), [40, 110, 20, 8, 14, 5, 3]);
    });
  });

  test('repite el período pedido también al agrupar', () async {
    final result = await _fake().statistics(
      from: DateTime.utc(2026, 9, 5),
      to: DateTime.utc(2026, 9, 20),
      grouping: AppointmentGrouping.specialty,
    );

    expect(result.from, DateTime.utc(2026, 9, 5));
    expect(result.to, DateTime.utc(2026, 9, 20));
  });
}
