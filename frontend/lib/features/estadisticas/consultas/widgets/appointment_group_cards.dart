import 'package:flutter/material.dart';

import '../../../../core/utils/ui_date.dart';
import '../models/appointment_statistics.dart';

/// El desglose de las consultas por estado: una tarjeta por grupo
/// (especialidad, médico, consultorio o día) con su total y los siete estados.
///
/// Se muestran de a [pageSize] y "Ver más" agrega otros tantos. Todo lo que
/// dice sale de la respuesta ([AppointmentStatistics.groupedBy] y `groups`),
/// no de lo que se eligió en pantalla. El State arranca de nuevo con cada
/// respuesta (el que la usa le pone una clave por respuesta), así que cambiar
/// de agrupación o volver a consultar vuelve a mostrar los primeros.
///
/// Una tarjeta por grupo y no una tabla: crece con el texto, los nombres
/// largos bajan de renglón y no hay desplazamiento horizontal.
class AppointmentGroupCards extends StatefulWidget {
  const AppointmentGroupCards({
    super.key,
    required this.statistics,
    required this.requestedGrouping,
  });

  final AppointmentStatistics statistics;

  /// Lo que se pidió en esta consulta; sin él (`null`) no hay desglose.
  final AppointmentGrouping? requestedGrouping;

  static const int pageSize = 20;

  /// Ancho mínimo de una tarjeta, separación entre tarjetas y tope de
  /// columnas. Con poco ancho (320 px) queda una sola columna.
  static const double minCardWidth = 300;
  static const double cardSpacing = 12;
  static const int maxColumns = 3;

  /// Cuántas columnas entran en [width] px: las que caben con el ancho mínimo
  /// y la separación, entre 1 y [maxColumns].
  static int columnsFor(double width) =>
      ((width + cardSpacing) / (minCardWidth + cardSpacing)).floor().clamp(
        1,
        maxColumns,
      );

  /// "Consultas por especialidad", "por médico", etc.
  static String titleOf(AppointmentGrouping grouping) => switch (grouping) {
    AppointmentGrouping.specialty => 'Consultas por especialidad',
    AppointmentGrouping.doctor => 'Consultas por médico',
    AppointmentGrouping.clinic => 'Consultas por consultorio',
    AppointmentGrouping.date => 'Consultas por fecha',
  };

  /// El nombre de la tarjeta según la agrupación del grupo.
  static String nameOf(AppointmentGrouping grouping, AppointmentGroup group) {
    if (grouping == AppointmentGrouping.date) {
      final date = group.date;
      return date == null ? 'Sin nombre' : formatUiDate(date);
    }
    final name = group.name;
    if (name == null || name.isEmpty) return 'Sin nombre';
    return switch (grouping) {
      AppointmentGrouping.doctor => _join(name, group.lastName, ' ', ''),
      AppointmentGrouping.clinic => _join(name, group.location, ' (', ')'),
      _ => name,
    };
  }

  static String _join(String name, String? extra, String open, String close) =>
      extra == null || extra.isEmpty ? name : '$name$open$extra$close';

  /// "1 consulta"; con otra cantidad, "N consultas".
  static String countText(int count) =>
      '$count ${count == 1 ? 'consulta' : 'consultas'}';

  @override
  State<AppointmentGroupCards> createState() => _AppointmentGroupCardsState();
}

class _AppointmentGroupCardsState extends State<AppointmentGroupCards> {
  int _visible = AppointmentGroupCards.pageSize;

  @override
  Widget build(BuildContext context) {
    final groups = widget.statistics.groups;
    final grouping = widget.statistics.groupedBy;
    if (widget.requestedGrouping == null) return const SizedBox.shrink();
    if (groups == null || grouping == null) {
      return const _Notice(
        noticeKey: Key('stats-groups-unavailable'),
        text: 'El desglose no está disponible por ahora',
      );
    }
    final theme = Theme.of(context);
    final shown = groups.length < _visible ? groups.length : _visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppointmentGroupCards.titleOf(grouping),
          key: const Key('stats-groups-title'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          const _Notice(
            noticeKey: Key('stats-groups-empty'),
            text: 'Sin consultas en el período',
          )
        else ...[
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = AppointmentGroupCards.cardSpacing;
              final columns = AppointmentGroupCards.columnsFor(
                constraints.maxWidth,
              );
              final cardWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              // Wrap: de izquierda a derecha y luego hacia abajo, en el orden
              // del servidor. Cada tarjeta con su altura natural.
              return Wrap(
                key: const Key('stats-groups-wrap'),
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (var i = 0; i < shown; i++)
                    SizedBox(
                      width: cardWidth,
                      child: _GroupCard(
                        index: i,
                        grouping: grouping,
                        group: groups[i],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppointmentGroupCards.cardSpacing),
          if (groups.length > AppointmentGroupCards.pageSize) ...[
            const SizedBox(height: 4),
            Text(
              'Mostrando $shown de ${groups.length}',
              key: const Key('stats-groups-shown'),
              textAlign: TextAlign.center,
            ),
          ],
          if (shown < groups.length) ...[
            const SizedBox(height: 8),
            Center(
              child: OutlinedButton(
                key: const Key('stats-groups-more'),
                onPressed: () =>
                    setState(() => _visible += AppointmentGroupCards.pageSize),
                child: const Text('Ver más'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.noticeKey, required this.text});

  final Key noticeKey;
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, key: noticeKey, textAlign: TextAlign.center);
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.index,
    required this.grouping,
    required this.group,
  });

  final int index;
  final AppointmentGrouping grouping;
  final AppointmentGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = AppointmentGroupCards.nameOf(grouping, group);
    final total = AppointmentGroupCards.countText(group.total);
    final label = StringBuffer('$name, $total');
    for (final key in kStatisticsStatusOrder) {
      label.write('. ${statisticsStatusLabel(key)}: ${group.counts[key]}');
    }
    // Una sola lectura por tarjeta: sus textos no se leen de a uno.
    return Semantics(
      key: Key('stats-group-card-$index'),
      container: true,
      label: label.toString(),
      child: ExcludeSemantics(
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(total, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                for (var i = 0; i < kStatisticsStatusOrder.length; i++) ...[
                  // Una línea fina entre filas, no arriba de la primera ni
                  // debajo de la última.
                  if (i > 0)
                    Divider(
                      key: Key('stats-group-row-divider-$index-$i'),
                      height: 1,
                      thickness: 1,
                      color: theme.colorScheme.outlineVariant,
                    ),
                  // Fondo apenas distinto en las filas pares. El color sale
                  // del tema, así que sirve en claro y en oscuro; el texto no
                  // cambia de color y la información no depende de él.
                  Container(
                    key: Key('stats-group-$index-row-$i'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: i.isEven
                          ? theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.4)
                          : null,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      key: Key('stats-group-$index-state-$i'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            statisticsStatusLabel(kStatisticsStatusOrder[i]),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${group.counts[kStatisticsStatusOrder[i]]}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
