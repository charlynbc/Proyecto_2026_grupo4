import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/refetch_when_visible_again.dart';
import '../models/availability_query.dart';
import '../models/available_number.dart';
import 'agenda_repository_provider.dart';

/// Los números libres para [AvailabilityQuery]. `autoDispose`: al cambiar de
/// filtro no queda cacheada una disponibilidad vieja. El shell conserva la
/// pantalla montada, así que al volver a verla, o al volver a la app, se pide
/// de nuevo: otro socio pudo tomar un número. Sin reintento automático
/// (`retry` en `null`): la pantalla avisa enseguida y ofrece "Reintentar".
final availabilityProvider = FutureProvider.autoDispose
    .family<List<AvailableNumber>, AvailabilityQuery>((ref, query) async {
      refetchWhenVisibleAgain(ref, ref.invalidateSelf);
      final repository = await ref.watch(agendaRepositoryProvider.future);
      return repository.listAvailability(query);
    }, retry: (_, _) => null);
