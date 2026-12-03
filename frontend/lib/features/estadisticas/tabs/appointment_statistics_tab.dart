import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/ui_date.dart';
import '../../../core/widgets/centered_content.dart';
import '../consultas/models/appointment_statistics.dart';
import '../consultas/providers/appointment_statistics_provider.dart';
import '../consultas/repositories/appointment_statistics_repository.dart';
import '../widgets/period_filter.dart';
import '../widgets/period_label.dart';
import '../consultas/widgets/appointment_group_cards.dart';
import '../consultas/widgets/appointment_status_bars.dart';
import '../consultas/widgets/appointment_summary_cards.dart';

const String _sessionExpiredMessage =
    'Tu sesión venció. Iniciá sesión nuevamente.';
const String _forbiddenMessage =
    'Tu cuenta no tiene permiso para ver las estadísticas.';
const String _periodErrorMessage =
    'La fecha Desde no puede ser posterior a la fecha Hasta.';

/// Pestaña "Consultas por estado" de las estadísticas del administrador
/// (RF-41): el total de consultas del período, cuántas hay en cada uno de los
/// siete estados y la tasa de cancelación por el socio.
///
/// Al abrir consulta sin fechas (el servidor usa el mes en curso) y llena
/// Desde y Hasta con lo que devolvió, solo para mostrarlo. Al consultar se
/// mandan únicamente las fechas que el usuario eligió.
class AppointmentStatisticsTab extends ConsumerStatefulWidget {
  const AppointmentStatisticsTab({super.key});

  @override
  ConsumerState<AppointmentStatisticsTab> createState() =>
      _AppointmentStatisticsTabState();
}

const List<({String label, AppointmentGrouping? grouping})> _groupingOptions = [
  (label: 'Sin agrupar', grouping: null),
  (label: 'Especialidad', grouping: AppointmentGrouping.specialty),
  (label: 'Médico', grouping: AppointmentGrouping.doctor),
  (label: 'Consultorio', grouping: AppointmentGrouping.clinic),
  (label: 'Fecha', grouping: AppointmentGrouping.date),
];

class _AppointmentStatisticsTabState
    extends ConsumerState<AppointmentStatisticsTab>
    with AutomaticKeepAliveClientMixin<AppointmentStatisticsTab> {
  final _fromController = TextEditingController();
  final _toController = TextEditingController();

  /// Lo que eligió el usuario; lo que llena la respuesta no entra acá.
  DateTime? _chosenFrom;
  DateTime? _chosenTo;

  /// La consulta en pantalla, para que "Reintentar" la repita igual.
  DateTime? _requestedFrom;
  DateTime? _requestedTo;
  AppointmentGrouping? _requestedGrouping;

  /// El desglose elegido; `null` es "Sin agrupar". Vive en el State, así que
  /// el keep-alive lo conserva al cambiar de pestaña.
  AppointmentGrouping? _grouping;

  AppointmentStatistics? _result;
  String? _error;
  String? _periodError;
  bool _loading = true;

  /// Para descartar una respuesta que llega después de otra consulta más nueva.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _fetch(null, null, null);
  }

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  Future<void> _fetch(
    DateTime? from,
    DateTime? to,
    AppointmentGrouping? grouping,
  ) async {
    _requestedFrom = from;
    _requestedTo = to;
    _requestedGrouping = grouping;
    final id = ++_requestId;
    if (!_loading || _error != null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repository = await ref.read(
        appointmentStatisticsRepositoryProvider.future,
      );
      final result = await repository.statistics(
        from: from,
        to: to,
        grouping: grouping,
      );
      if (!mounted || id != _requestId) return;
      _fromController.text = formatUiDate(result.from);
      _toController.text = formatUiDate(result.to);
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _error = _messageOf(error);
        _loading = false;
      });
    }
  }

  static String _messageOf(Object error) {
    if (error is AppointmentStatisticsException) {
      return switch (error.failure) {
        AppointmentStatisticsFailure.unauthenticated => _sessionExpiredMessage,
        AppointmentStatisticsFailure.forbidden => _forbiddenMessage,
        AppointmentStatisticsFailure.validation => error.message,
        AppointmentStatisticsFailure.other => kApiGenericMessage,
      };
    }
    return kApiGenericMessage;
  }

  void _consult() {
    final from = _chosenFrom;
    final to = _chosenTo;
    if (from != null && to != null && from.isAfter(to)) {
      setState(() => _periodError = _periodErrorMessage);
      return;
    }
    setState(() => _periodError = null);
    _fetch(from, to, _grouping);
  }

  void _selectGrouping(AppointmentGrouping? grouping) {
    if (grouping == _grouping) return;
    setState(() => _grouping = grouping);
    _fetch(_chosenFrom, _chosenTo, grouping);
  }

  /// Se conserva el State al cambiar de pestaña: no se pierden el período ni
  /// los filtros, y no se vuelve a pedir al servidor.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final result = _result;
    return CenteredContent(
      maxWidth: 900,
      // Arriba: el formulario no se mueve cuando cambian los resultados.
      alignment: Alignment.topCenter,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Agrupar por', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _groupingOptions)
                ChoiceChip(
                  label: Text(option.label),
                  selected: _grouping == option.grouping,
                  onSelected: _loading
                      ? null
                      : (selected) {
                          if (selected) _selectGrouping(option.grouping);
                        },
                ),
            ],
          ),
          const SizedBox(height: 16),
          PeriodFilter(
            fromController: _fromController,
            toController: _toController,
            onFromChanged: (date) => _chosenFrom = date,
            onToChanged: (date) => _chosenTo = date,
            onConsult: _loading ? null : _consult,
            errorText: _periodError,
          ),
          const SizedBox(height: 24),
          if (_loading)
            const _Loading()
          else if (_error != null)
            _ErrorNotice(
              message: _error!,
              onRetry: () =>
                  _fetch(_requestedFrom, _requestedTo, _requestedGrouping),
            )
          else if (result != null)
            _Results(result: result, requestedGrouping: _requestedGrouping),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    // Un ícono quieto y no un indicador que gira: uno animado mantiene
    // ocupado al motor de frames y los tests de la pantalla de estadísticas
    // (que no reemplazan el repository) no terminan nunca de asentarse.
    return const Column(
      key: Key('stats-loading'),
      children: [
        Icon(Icons.hourglass_top, size: 32),
        SizedBox(height: 12),
        Text('Calculando estadísticas'),
      ],
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          message,
          key: const Key('stats-error'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('stats-retry'),
          onPressed: onRetry,
          child: const Text('Reintentar'),
        ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.result, required this.requestedGrouping});

  final AppointmentStatistics result;
  final AppointmentGrouping? requestedGrouping;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PeriodLabel(from: result.from, to: result.to),
        const SizedBox(height: 12),
        AppointmentSummaryCards(statistics: result),
        const SizedBox(height: 24),
        // Con total cero no hay estado vacío aparte: las siete filas siguen,
        // sin barras. El gráfico lleva el nombre y la cantidad de cada estado,
        // así que no hay lista debajo.
        AppointmentStatusBars(statistics: result),
        if (requestedGrouping != null) ...[
          const SizedBox(height: 24),
          // Una clave por respuesta: cada una arranca en los primeros 20.
          AppointmentGroupCards(
            key: ObjectKey(result),
            statistics: result,
            requestedGrouping: requestedGrouping,
          ),
        ],
      ],
    );
  }
}
