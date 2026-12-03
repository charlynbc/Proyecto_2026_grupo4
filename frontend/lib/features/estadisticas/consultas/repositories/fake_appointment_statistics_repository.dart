import '../../../../core/utils/uruguay_time.dart';
import '../models/appointment_statistics.dart';
import 'appointment_statistics_repository.dart';

/// Implementación en memoria para `USE_FAKES=true`. No depende de otro fake.
///
/// Devuelve siempre el ejemplo del contrato, salvo con un período de un solo
/// día (Desde igual a Hasta), que devuelve todo en cero. No filtra por otra
/// cosa: repite el período pedido (o el mes en curso del reloj si no se pidió
/// ninguno). La respuesta se arma desde JSON, como llega del servidor, así que
/// el `10` entero pasa por la misma lectura que la respuesta real.
///
/// Con una agrupación suma `agruparPor` e `items` con los mismos totales de
/// arriba repartidos entre los grupos: cada columna de estados suma el total
/// del estado. Especialidad, médico y consultorio van de mayor a menor total
/// y luego por nombre, como los manda el servidor. Por fecha hay un grupo por
/// día hábil del período (hasta 15, de más antiguo a más nuevo) con los totales
/// repartidos en partes enteras. Un período de un solo día no tiene grupos.
class FakeAppointmentStatisticsRepository
    implements AppointmentStatisticsRepository {
  FakeAppointmentStatisticsRepository({
    this.latency = const Duration(milliseconds: 300),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration latency;
  final DateTime Function() _clock;

  /// Los siete conteos por estado, en el orden de [kStatisticsStatusOrder]:
  /// AGENDADA, ATENDIDA, CANCELADA_SOCIO, CANCELADA_INSTITUCION, NO_ASISTIO,
  /// NO_ATENDIDA y NO_SE_PRESENTO. Suman 40, 110, 20, 8, 14, 5 y 3.
  static const _specialties = [
    _Row(id: 1, name: 'Medicina General', counts: [16, 44, 8, 3, 6, 2, 1]),
    _Row(id: 3, name: 'Cardiología', counts: [10, 30, 4, 1, 3, 1, 1]),
    _Row(id: 2, name: 'Pediatría', counts: [8, 22, 5, 2, 2, 1, 0]),
    _Row(id: 4, name: 'Dermatología', counts: [6, 14, 3, 2, 3, 1, 1]),
  ];

  static const _doctors = [
    _Row(
      id: 17,
      name: 'Carla',
      lastName: 'Méndez',
      counts: [12, 33, 6, 2, 5, 1, 1],
    ),
    _Row(
      id: 19,
      name: 'Florencia',
      lastName: 'Acosta',
      counts: [10, 29, 5, 2, 3, 2, 1],
    ),
    _Row(
      id: 18,
      name: 'Esteban',
      lastName: 'Silva',
      counts: [10, 28, 5, 2, 3, 1, 1],
    ),
    _Row(
      id: 21,
      name: 'Marta',
      lastName: 'Rodríguez',
      counts: [8, 20, 4, 2, 3, 1, 0],
    ),
  ];

  static const _clinics = [
    _Row(
      id: 3,
      name: 'Consultorio 3',
      location: 'Planta baja',
      counts: [18, 50, 9, 4, 6, 2, 1],
    ),
    _Row(
      id: 7,
      name: 'Consultorio 7',
      location: 'Piso 1',
      counts: [13, 36, 7, 2, 5, 2, 1],
    ),
    _Row(
      id: 12,
      name: 'Consultorio 12',
      location: 'Piso 2',
      counts: [9, 24, 4, 2, 3, 1, 1],
    ),
  ];

  /// Los días que se muestran por fecha como máximo.
  static const _maxDays = 15;

  static String _day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static Map<String, dynamic> _item(_Row row) => {
    'id': row.id,
    'nombre': row.name,
    'apellido': row.lastName,
    'ubicacion': row.location,
    'fecha': null,
    'estados': <String, dynamic>{
      for (var i = 0; i < kStatisticsStatusOrder.length; i++)
        kStatisticsStatusOrder[i]: row.counts[i],
    },
    'total': row.total,
  };

  /// Los días hábiles (de lunes a viernes) de [start] a [end], los primeros
  /// [_maxDays], de más antiguo a más nuevo.
  static List<DateTime> _weekdays(DateTime start, DateTime end) {
    final days = <DateTime>[];
    for (
      var day = start;
      !day.isAfter(end) && days.length < _maxDays;
      day = DateTime.utc(day.year, day.month, day.day + 1)
    ) {
      if (day.weekday != DateTime.saturday && day.weekday != DateTime.sunday) {
        days.add(day);
      }
    }
    return days;
  }

  /// Reparte los totales de arriba entre los días: cada estado, en partes
  /// enteras, y el resto a los primeros días. Las columnas siguen sumando el
  /// total de cada estado.
  static List<Map<String, dynamic>> _dayItems(DateTime start, DateTime end) {
    final days = _weekdays(start, end);
    final totals = [for (final row in _specialties) row.counts].fold<List<int>>(
      List.filled(kStatisticsStatusOrder.length, 0),
      (sum, counts) => [
        for (var i = 0; i < sum.length; i++) sum[i] + counts[i],
      ],
    );
    return [
      for (var d = 0; d < days.length; d++)
        {
          ..._item(
            _Row(
              id: 0,
              name: '',
              counts: [
                for (final count in totals)
                  count ~/ days.length + (d < count % days.length ? 1 : 0),
              ],
            ),
          ),
          'id': null,
          'nombre': null,
          'fecha': _day(days[d]),
        },
    ];
  }

  /// Los grupos de [grouping] ya en el orden del servidor.
  static List<Map<String, dynamic>> _items(
    AppointmentGrouping grouping,
    DateTime start,
    DateTime end,
  ) {
    final rows = switch (grouping) {
      AppointmentGrouping.specialty => _specialties,
      AppointmentGrouping.doctor => _doctors,
      AppointmentGrouping.clinic => _clinics,
      AppointmentGrouping.date => null,
    };
    if (rows == null) return _dayItems(start, end);
    return [for (final row in rows) _item(row)];
  }

  @override
  Future<AppointmentStatistics> statistics({
    DateTime? from,
    DateTime? to,
    AppointmentGrouping? grouping,
  }) async {
    await Future<void>.delayed(latency);
    final now = UruguayTime.toUruguay(_clock());
    final start = from ?? DateTime.utc(now.year, now.month);
    final end = to ?? DateTime.utc(now.year, now.month + 1, 0);
    if (start.isAfter(end)) {
      throw const AppointmentStatisticsException(
        AppointmentStatisticsFailure.validation,
        'desde no puede ser posterior a hasta',
      );
    }
    final oneDay = start == end;
    return AppointmentStatistics.fromJson({
      'desde': _day(start),
      'hasta': _day(end),
      'estados': <String, dynamic>{
        'AGENDADA': oneDay ? 0 : 40,
        'ATENDIDA': oneDay ? 0 : 110,
        'CANCELADA_SOCIO': oneDay ? 0 : 20,
        'CANCELADA_INSTITUCION': oneDay ? 0 : 8,
        'NO_ASISTIO': oneDay ? 0 : 14,
        'NO_ATENDIDA': oneDay ? 0 : 5,
        'NO_SE_PRESENTO': oneDay ? 0 : 3,
      },
      'totalConsultas': oneDay ? 0 : 200,
      'canceladasPorSocio': oneDay ? 0 : 20,
      // Entero, como puede mandarlo el servidor.
      'porcentajeCancelacion': oneDay ? null : 10,
      'porcentajeCancelacionTexto': oneDay ? 'Sin datos' : '10 %',
      if (grouping != null) ...{
        'agruparPor': grouping.apiValue,
        'items': oneDay
            ? <Map<String, dynamic>>[]
            : _items(grouping, start, end),
      },
    });
  }
}

class _Row {
  const _Row({
    required this.id,
    required this.name,
    this.lastName,
    this.location,
    required this.counts,
  });

  final int id;
  final String name;
  final String? lastName;
  final String? location;
  final List<int> counts;

  int get total => counts.fold(0, (sum, count) => sum + count);
}
