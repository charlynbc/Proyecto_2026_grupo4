import 'package:agenda_medica/features/estadisticas/consultas/models/appointment_statistics.dart';

/// Las siete claves del servidor en el orden en que se muestran, escritas a
/// mano (no se toman de la implementación).
const statusKeys = [
  'AGENDADA',
  'ATENDIDA',
  'CANCELADA_SOCIO',
  'CANCELADA_INSTITUCION',
  'NO_ASISTIO',
  'NO_ATENDIDA',
  'NO_SE_PRESENTO',
];

/// Las siete etiquetas en el mismo orden, escritas a mano.
const statusLabels = [
  'Agendada',
  'Atendida',
  'Cancelada por el socio',
  'Cancelada por la institución',
  'No asistió',
  'No atendida',
  'No se presentó a la consulta',
];

/// Un grupo ya leído, con los siete estados en el orden de [statusKeys].
AppointmentGroup groupOf({
  int? id,
  String? name,
  String? lastName,
  String? location,
  DateTime? date,
  List<int> counts = const [10, 30, 4, 1, 3, 1, 1],
  int total = 50,
}) => AppointmentGroup(
  id: id,
  name: name,
  lastName: lastName,
  location: location,
  date: date,
  counts: {
    for (var i = 0; i < statusKeys.length; i++) statusKeys[i]: counts[i],
  },
  total: total,
);

/// La respuesta de ejemplo del contrato de `GET /api/estadisticas/consultas`.
Map<String, dynamic> contractBody() => {
  'desde': '2026-10-01',
  'hasta': '2026-10-31',
  'estados': <String, dynamic>{
    'AGENDADA': 40,
    'ATENDIDA': 110,
    'CANCELADA_SOCIO': 20,
    'CANCELADA_INSTITUCION': 8,
    'NO_ASISTIO': 14,
    'NO_ATENDIDA': 5,
    'NO_SE_PRESENTO': 3,
  },
  'totalConsultas': 200,
  'canceladasPorSocio': 20,
  'porcentajeCancelacion': 10.0,
  'porcentajeCancelacionTexto': '10 %',
};

/// Un item de `items` como lo manda el servidor: los siete estados siempre y
/// los campos que no aplican a la agrupación en `null`. [counts] va en el
/// orden de [statusKeys].
Map<String, dynamic> groupItemBody({
  int? id,
  String? name,
  String? lastName,
  String? location,
  String? date,
  List<int> counts = const [10, 30, 4, 1, 3, 1, 1],
  int total = 50,
}) => {
  'id': id,
  'nombre': name,
  'apellido': lastName,
  'ubicacion': location,
  'fecha': date,
  'estados': <String, dynamic>{
    for (var i = 0; i < statusKeys.length; i++) statusKeys[i]: counts[i],
  },
  'total': total,
};

/// La respuesta del contrato con `agruparPor` e `items` al final.
Map<String, dynamic> groupedBody(
  String groupedBy,
  List<Map<String, dynamic>> items,
) => contractBody()
  ..['agruparPor'] = groupedBy
  ..['items'] = items;

/// El mapa `estados` de [body], para tocarlo en un test.
Map<String, dynamic> statesOf(Map<String, dynamic> body) =>
    body['estados'] as Map<String, dynamic>;

/// Un `AppointmentStatistics` armado a mano para las pruebas de pantalla, con
/// [counts] en el orden de [statusKeys].
AppointmentStatistics statisticsOf({
  List<int> counts = const [40, 110, 20, 8, 14, 5, 3],
  int total = 200,
  int cancelled = 20,
  double? percentage = 10.0,
  String percentageText = '10 %',
  AppointmentGrouping? groupedBy,
  List<AppointmentGroup>? groups,
}) => AppointmentStatistics(
  groupedBy: groupedBy,
  groups: groups,
  from: DateTime.utc(2026, 10, 1),
  to: DateTime.utc(2026, 10, 31),
  counts: {
    for (var i = 0; i < statusKeys.length; i++) statusKeys[i]: counts[i],
  },
  total: total,
  cancelledBySocio: cancelled,
  percentage: percentage,
  percentageText: percentageText,
);
