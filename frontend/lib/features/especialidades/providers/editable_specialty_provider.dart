import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/specialty.dart';
import 'specialty_repository_provider.dart';

/// La especialidad que se está corrigiendo, o `null` si no está. Se pide al
/// abrir la pantalla y no usa el catálogo compartido, para no arrancar el
/// formulario con datos viejos. No se refresca al volver: pisaría lo que se
/// está escribiendo.
final editableSpecialtyProvider = FutureProvider.autoDispose
    .family<Specialty?, int>((ref, id) async {
      final repository = await ref.watch(specialtyRepositoryProvider.future);
      final items = await repository.list();
      return items.where((item) => item.id == id).firstOrNull;
    }, retry: (_, _) => null);
