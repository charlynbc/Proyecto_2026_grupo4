import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/centered_content.dart';
import '../../auth/widgets/logout_button.dart';
import '../models/specialty.dart';
import '../providers/specialty_filters_controller.dart';
import '../providers/specialty_search_provider.dart';
import '../repositories/specialty_search_repository.dart';
import '../specialty_sorting.dart';
import '../widgets/specialty_filter_bar.dart';

const String kSpecialtiesPath = '/admin/especialidades';
const String kNewSpecialtyPath = '/admin/especialidades/nueva';
const String kImportSpecialtiesPath = '/admin/especialidades/importar';

/// La pantalla para corregir la especialidad [id] (RF-38).
String specialtyEditPath(int id) => '$kSpecialtiesPath/$id/corregir';

/// Consulta de especialidades con filtros (RF-36) y acceso al alta (RF-29).
class SpecialtiesScreen extends ConsumerWidget {
  const SpecialtiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final specialties = ref.watch(specialtySearchProvider);
    final filters = ref.watch(specialtyFiltersControllerProvider);
    final hasFilters =
        (filters.name?.trim().isNotEmpty ?? false) ||
        filters.requiresReferral != null;
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Especialidades'),
        actions: const [LogoutButton()],
      ),
      body: CenteredContent(
        maxWidth: 600,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // En un Wrap alineado a la derecha: a 320 px los botones pasan a
            // dos renglones en vez de desbordar.
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('specialties-import-button'),
                  onPressed: () => context.go(kImportSpecialtiesPath),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Cargar desde CSV'),
                ),
                FilledButton.icon(
                  onPressed: () => context.go(kNewSpecialtyPath),
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva especialidad'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SpecialtyFilterBar(
              order: filters.order,
              ascending: filters.ascending,
              onSort: (order, ascending) => ref
                  .read(specialtyFiltersControllerProvider.notifier)
                  .sortBy(order, ascending: ascending),
              onSearch: (selected) => ref
                  .read(specialtyFiltersControllerProvider.notifier)
                  .apply(
                    name: selected.name,
                    requiresReferral: selected.requiresReferral,
                    order: selected.order,
                  ),
              onClear: () =>
                  ref.read(specialtyFiltersControllerProvider.notifier).clear(),
            ),
            const SizedBox(height: 16),
            ...specialties.when(
              // Al volver a verse la pantalla queda la lista anterior mientras
              // llega la nueva. Tras un error no: con el dato anterior guardado
              // dentro del error, "Reintentar" no mostraría la carga. Cambiar
              // un filtro o el orden, Buscar y Limpiar sí ocultan la lista con
              // el indicador de carga.
              skipLoadingOnRefresh:
                  specialties.hasValue && !specialties.hasError,
              skipLoadingOnReload: false,
              loading: () => const [Center(child: CircularProgressIndicator())],
              error: (error, _) => [
                Text(
                  _errorMessage(error),
                  style: TextStyle(color: colorScheme.error),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    onPressed: () => ref.invalidate(specialtySearchProvider),
                    child: const Text('Reintentar'),
                  ),
                ),
              ],
              data: (found) {
                final items = sortSpecialties(
                  found,
                  ascending: filters.ascending,
                );
                return items.isEmpty
                    ? [
                        if (hasFilters)
                          const Text(
                            'No hay especialidades que coincidan.',
                            key: Key('specialty-filter-empty'),
                          )
                        else
                          const Text(
                            'Todavía no hay especialidades registradas.',
                          ),
                      ]
                    : [for (final item in items) _SpecialtyTile(item)];
              },
            ),
          ],
        ),
      ),
    );
  }

  String _errorMessage(Object error) => switch (error) {
    SpecialtySearchException(failure: SpecialtySearchFailure.unauthenticated) =>
      'Tu sesión venció. Iniciá sesión nuevamente.',
    SpecialtySearchException(failure: SpecialtySearchFailure.forbidden) =>
      'Tu cuenta no tiene permiso para ver las especialidades.',
    SpecialtySearchException(failure: SpecialtySearchFailure.validation) =>
      apiMessageOf(error),
    _ => 'No pudimos cargar las especialidades. Intentá de nuevo.',
  };
}

class _SpecialtyTile extends StatelessWidget {
  const _SpecialtyTile(this.specialty);

  /// Por debajo de este ancho de la fila, "Requiere pase" o "Libre" pasa
  /// debajo del nombre. Es el mismo corte que usa la barra de filtros.
  static const double _narrowWidth = 500;

  final Specialty specialty;

  @override
  Widget build(BuildContext context) {
    final label = specialty.requiresReferral ? 'Requiere pase' : 'Libre';
    final edit = IconButton(
      key: Key('specialty-edit-${specialty.id}'),
      tooltip: 'Corregir',
      icon: const Icon(Icons.edit_outlined),
      onPressed: () => context.go(specialtyEditPath(specialty.id)),
    );
    // Con poco ancho el texto a la derecha le saca lugar al nombre y lo parte
    // a mitad de palabra: va debajo y a la derecha queda solo el lápiz.
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < _narrowWidth;
        return Card(
          child: ListTile(
            title: Text(specialty.name),
            subtitle: narrow ? Text(label) : null,
            trailing: narrow
                ? edit
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Text(label), edit],
                  ),
          ),
        );
      },
    );
  }
}
