import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/refetch_when_visible_again.dart';
import '../models/specialty.dart';
import '../models/specialty_filters.dart';
import 'specialty_filters_controller.dart';
import 'specialty_search_repository_provider.dart';

/// Consulta ascendente: nombre, pase, criterio y recargas explícitas.
/// El sentido no se observa ni se envía al repositorio: la pantalla lo aplica
/// con `sortSpecialties`. Al volver a verse la pantalla (otra sección o el
/// segundo plano) se pide de nuevo con los mismos filtros. La pantalla tiene
/// que observar este provider directamente: a través de otro provider,
/// `refetchWhenVisibleAgain` entra en un bucle.
final specialtySearchProvider = FutureProvider.autoDispose<List<Specialty>>((
  ref,
) async {
  refetchWhenVisibleAgain(ref, ref.invalidateSelf);
  final controller = ref.watch(specialtyFiltersControllerProvider.notifier);
  final query = ref.watch(
    specialtyFiltersControllerProvider.select(
      (filters) => (
        name: filters.name,
        requiresReferral: filters.requiresReferral,
        order: filters.order,
        revision: controller.searchRevision,
      ),
    ),
  );
  final repository = await ref.watch(specialtySearchRepositoryProvider.future);
  return repository.search(
    SpecialtyFilters(
      name: query.name,
      requiresReferral: query.requiresReferral,
      order: query.order,
    ),
  );
}, retry: (_, _) => null);
