import 'models/specialty.dart';

/// Resuelve el sentido de una lista de especialidades. El servidor ya la manda
/// en el orden pedido (por nombre o por fecha de alta, siempre ascendente), así
/// que no la vuelve a ordenar: con [ascending] en `false` devuelve una copia
/// invertida. No consulta nada y no modifica [items].
List<Specialty> sortSpecialties(
  List<Specialty> items, {
  required bool ascending,
}) => ascending ? List.of(items) : items.reversed.toList();
