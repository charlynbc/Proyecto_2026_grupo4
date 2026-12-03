import 'package:flutter/material.dart';

/// La explicación de qué mide cada fila de "Utilización por turno" (RF-40).
/// Va en tamaño chico y color apagado, como la nota de la demanda por
/// especialidad.
class ShiftUtilizationNote extends StatelessWidget {
  const ShiftUtilizationNote({super.key});

  static const String text =
      'Cada fila es un turno semanal: muestra cuántos de sus números se '
      'ocuparon sobre los que se ofrecieron en las fechas del período (cuenta '
      'la fecha del turno, no la del agendamiento) y la barra es ese '
      'porcentaje. Las consultas canceladas dejan el número libre.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      key: const Key('stats-shift-note'),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
