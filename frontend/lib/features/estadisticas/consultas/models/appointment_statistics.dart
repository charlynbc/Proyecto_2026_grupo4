import '../../../agenda/models/agenda_time.dart';

/// Los siete estados de una consulta, en el orden fijo de la pantalla.
const List<String> kStatisticsStatusOrder = [
  'AGENDADA',
  'ATENDIDA',
  'CANCELADA_SOCIO',
  'CANCELADA_INSTITUCION',
  'NO_ASISTIO',
  'NO_ATENDIDA',
  'NO_SE_PRESENTO',
];

/// La etiqueta en español de un estado de [kStatisticsStatusOrder]. Un estado
/// desconocido tira `FormatException`, en vez de mostrarse sin avisar.
String statisticsStatusLabel(String key) => switch (key) {
  'AGENDADA' => 'Agendada',
  'ATENDIDA' => 'Atendida',
  'CANCELADA_SOCIO' => 'Cancelada por el socio',
  'CANCELADA_INSTITUCION' => 'Cancelada por la institución',
  'NO_ASISTIO' => 'No asistió',
  'NO_ATENDIDA' => 'No atendida',
  'NO_SE_PRESENTO' => 'No se presentó a la consulta',
  _ => throw FormatException('Estado de consulta desconocido', key),
};

/// Cómo se desglosan las consultas. El valor que viaja en `agruparPor` va
/// siempre en mayúsculas.
enum AppointmentGrouping {
  specialty,
  doctor,
  clinic,
  date;

  String get apiValue => switch (this) {
    AppointmentGrouping.specialty => 'ESPECIALIDAD',
    AppointmentGrouping.doctor => 'MEDICO',
    AppointmentGrouping.clinic => 'CONSULTORIO',
    AppointmentGrouping.date => 'FECHA',
  };

  /// La agrupación de un `agruparPor` del servidor. Uno desconocido tira
  /// `FormatException`.
  static AppointmentGrouping fromApi(String value) => values.firstWhere(
    (grouping) => grouping.apiValue == value,
    orElse: () => throw FormatException('Agrupación desconocida', value),
  );
}

/// Los siete conteos de un mapa `estados`. Siempre vienen los siete; uno de
/// más o de menos es un error, no algo que se ignore.
Map<String, int> _readStates(Map<String, dynamic> states) {
  if (states.length != kStatisticsStatusOrder.length ||
      !states.keys.every(kStatisticsStatusOrder.contains)) {
    throw FormatException(
      'Estados de consulta inesperados',
      states.keys.toList(),
    );
  }
  return {for (final key in kStatisticsStatusOrder) key: states[key] as int};
}

/// Un item de `items` de `GET /api/estadisticas/consultas` con `agruparPor`.
///
/// Según la agrupación solo vienen algunos campos y los demás son `null`:
/// ESPECIALIDAD trae [id] y [name]; MEDICO, además [lastName]; CONSULTORIO,
/// además [location]; FECHA solo [date].
class AppointmentGroup {
  const AppointmentGroup({
    this.id,
    this.name,
    this.lastName,
    this.location,
    this.date,
    required this.counts,
    required this.total,
  });

  final int? id;
  final String? name;
  final String? lastName;
  final String? location;

  /// El día, como clave de día en UTC.
  final DateTime? date;

  /// Cantidad de consultas del grupo por estado, con las claves de
  /// [kStatisticsStatusOrder].
  final Map<String, int> counts;

  /// El total que manda el servidor (no se suma acá).
  final int total;

  factory AppointmentGroup.fromJson(Map<String, dynamic> json) {
    final date = json['fecha'] as String?;
    return AppointmentGroup(
      id: json['id'] as int?,
      name: json['nombre'] as String?,
      lastName: json['apellido'] as String?,
      location: json['ubicacion'] as String?,
      date: date == null ? null : parseApiDate(date),
      counts: _readStates(json['estados'] as Map<String, dynamic>),
      total: json['total'] as int,
    );
  }
}

/// La respuesta de `GET /api/estadisticas/consultas` (RF-41).
class AppointmentStatistics {
  const AppointmentStatistics({
    required this.from,
    required this.to,
    required this.counts,
    required this.total,
    required this.cancelledBySocio,
    required this.percentage,
    required this.percentageText,
    this.groupedBy,
    this.groups,
  });

  /// Primer y último día del período, como claves de día en UTC.
  final DateTime from;
  final DateTime to;

  /// Cantidad de consultas por estado, con las claves de
  /// [kStatisticsStatusOrder].
  final Map<String, int> counts;

  /// El total que manda el servidor (no se suma acá).
  final int total;
  final int cancelledBySocio;

  /// `null` cuando el total es cero.
  final double? percentage;

  /// El texto de la tasa tal cual lo manda el servidor ("10 %" o
  /// "Sin datos").
  final String percentageText;

  /// La agrupación de [groups], tal cual la devolvió el servidor. `null` sin
  /// `agruparPor`.
  final AppointmentGrouping? groupedBy;

  /// Un item por grupo, en el orden del servidor. `null` cuando la respuesta
  /// no trae `items` (sin agrupar, o un servidor que no los manda); lista
  /// vacía cuando se agrupó y no hay consultas.
  final List<AppointmentGroup>? groups;

  factory AppointmentStatistics.fromJson(Map<String, dynamic> json) {
    final groupedBy = json['agruparPor'] as String?;
    final items = json['items'] as List<dynamic>?;
    if (items != null && groupedBy == null) {
      throw const FormatException('Items sin agruparPor');
    }
    return AppointmentStatistics(
      from: parseApiDate(json['desde'] as String),
      to: parseApiDate(json['hasta'] as String),
      counts: _readStates(json['estados'] as Map<String, dynamic>),
      total: json['totalConsultas'] as int,
      cancelledBySocio: json['canceladasPorSocio'] as int,
      // El servidor puede mandar `10` o `10.0`.
      percentage: (json['porcentajeCancelacion'] as num?)?.toDouble(),
      percentageText: json['porcentajeCancelacionTexto'] as String,
      groupedBy: groupedBy == null
          ? null
          : AppointmentGrouping.fromApi(groupedBy),
      groups: items == null
          ? null
          : [
              for (final item in items)
                AppointmentGroup.fromJson(item as Map<String, dynamic>),
            ],
    );
  }
}
