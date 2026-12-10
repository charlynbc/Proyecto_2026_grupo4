import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/refetch_when_visible_again.dart';
import '../models/specialty.dart';
import 'specialty_repository_provider.dart';

/// El catálogo de especialidades. Lo usan el listado y el formulario de alta
/// de usuarios; el alta de una especialidad lo invalida, y al volver a una
/// pantalla que lo usa, o a la app, se pide de nuevo. Se observa directamente,
/// sin otro provider en el medio (ver `refetchWhenVisibleAgain`).
///
/// Sin reintento automático (`retry` en `null`): las pantallas muestran el
/// aviso con "Reintentar" apenas falla, en vez de esperar los reintentos de
/// Riverpod.
final specialtiesProvider = FutureProvider<List<Specialty>>((ref) async {
  refetchWhenVisibleAgain(ref, ref.invalidateSelf);
  final repository = await ref.watch(specialtyRepositoryProvider.future);
  return repository.list();
}, retry: (_, _) => null);
