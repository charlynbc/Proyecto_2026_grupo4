import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/clinic.dart';
import 'clinic_repository_provider.dart';

/// El consultorio que se está corrigiendo, o `null` si no está. Se pide al
/// abrir la pantalla y no usa el catálogo compartido, para no arrancar el
/// formulario con datos viejos. No se refresca al volver: pisaría lo que se
/// está escribiendo o un cambio hecho por otra persona.
final editableClinicProvider = FutureProvider.autoDispose.family<Clinic?, int>((
  ref,
  id,
) async {
  final repository = await ref.watch(clinicRepositoryProvider.future);
  final items = await repository.list();
  return items.where((item) => item.id == id).firstOrNull;
});
