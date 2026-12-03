import '../../../../core/network/api_exception.dart';
import '../models/appointment_statistics.dart';

abstract class AppointmentStatisticsRepository {
  /// Las consultas por estado entre [from] y [to] (inclusivos). Sin alguna de
  /// las dos fechas, el servidor usa el límite del mes en curso.
  ///
  /// Con [grouping] la respuesta trae además el desglose por ese criterio;
  /// sin él (`null`) el pedido es el de siempre.
  Future<AppointmentStatistics> statistics({
    DateTime? from,
    DateTime? to,
    AppointmentGrouping? grouping,
  });
}

enum AppointmentStatisticsFailure {
  unauthenticated,
  forbidden,
  validation,
  other,
}

class AppointmentStatisticsException extends ApiException {
  const AppointmentStatisticsException(this.failure, [super.message]);

  final AppointmentStatisticsFailure failure;
}
