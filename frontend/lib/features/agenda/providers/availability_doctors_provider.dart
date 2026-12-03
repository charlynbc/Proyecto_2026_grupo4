import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/refetch_when_visible_again.dart';
import '../models/doctor_with_specialties.dart';
import 'agenda_repository_provider.dart';

/// Todos los médicos activos con sus especialidades, para los desplegables de
/// la disponibilidad. Se pide al abrir la pantalla; filtrar por especialidad
/// se hace en el cliente con esta misma lista. `autoDispose`: al salir de la
/// pantalla no queda una lista vieja. El shell conserva la pantalla montada,
/// así que al volver a verla, o al volver a la app, se pide de nuevo: se pudo
/// dar de alta o de baja un médico. Sin reintento automático (`retry` en
/// `null`): la pantalla avisa enseguida y ofrece "Reintentar". La pantalla
/// tiene que observar este provider directamente: a través de otro provider,
/// `refetchWhenVisibleAgain` entra en un bucle.
final availabilityDoctorsProvider =
    FutureProvider.autoDispose<List<DoctorWithSpecialties>>((ref) async {
      refetchWhenVisibleAgain(ref, ref.invalidateSelf);
      final repository = await ref.watch(agendaRepositoryProvider.future);
      return repository.listDoctors();
    }, retry: (_, _) => null);
