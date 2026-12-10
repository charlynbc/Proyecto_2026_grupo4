import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/refetch_when_visible_again.dart';
import '../models/clinic.dart';
import '../natural_order.dart';
import 'clinic_repository_provider.dart';

/// El catálogo de consultorios, ordenado por nombre como lo lee una persona.
/// El alta de uno lo invalida, y al volver a una pantalla que lo usa, o a la
/// app, se pide de nuevo. Se observa directamente, sin otro provider en el
/// medio (ver `refetchWhenVisibleAgain`).
final clinicsProvider = FutureProvider<List<Clinic>>((ref) async {
  refetchWhenVisibleAgain(ref, ref.invalidateSelf);
  final repository = await ref.watch(clinicRepositoryProvider.future);
  final items = await repository.list();
  return sortedNaturally(items, (clinic) => clinic.name);
});
