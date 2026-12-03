import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/ui_date.dart';
import '../../../core/utils/uruguay_time.dart';
import '../../../core/widgets/centered_content.dart';
import '../../../core/widgets/ui_date_field.dart';
import '../../especialidades/providers/specialties_provider.dart';
import '../models/doctor.dart';
import '../models/shift.dart';
import '../models/shift_date_range.dart';
import '../models/shift_filters.dart';
import '../models/shift_number.dart';
import '../models/shift_state.dart';
import '../providers/doctors_provider.dart';
import '../providers/reinstatement_repository_provider.dart';
import '../providers/shift_repository_provider.dart';
import '../doctor_specialty_fields.dart';
import '../repositories/shift_reinstatement_repository.dart';

const String _cancelledAppointmentsWarning =
    'Las consultas que se cancelaron por la suspensión no se vuelven a '
    'agendar. Los socios tienen que pedir una nueva consulta.';

const String _missingSearchFields =
    'Elegí el médico, la especialidad y las dos fechas, y volvé a buscar.';

const String _emptySuspendedSearch =
    'No hay turnos suspendidos en ese rango. Probá con otras fechas.';

String _shiftSchedule(Shift shift) =>
    '${ShiftNumber.formatTime(shift.startMinutes)} – '
    '${ShiftNumber.formatTime(shift.endMinutes)}';

String _reinstatedNotice(int count) => count == 1
    ? 'Se volvió a habilitar 1 turno.'
    : 'Se volvieron a habilitar $count turnos.';

/// El funcionario elige turnos suspendidos de un rango y los vuelve a
/// habilitar. No cambia médico, especialidad, fecha, consultorio ni horarios.
class ReinstateShiftsScreen extends ConsumerStatefulWidget {
  const ReinstateShiftsScreen({super.key});

  @override
  ConsumerState<ReinstateShiftsScreen> createState() =>
      _ReinstateShiftsScreenState();
}

class _ReinstateShiftsScreenState extends ConsumerState<ReinstateShiftsScreen> {
  final _fromController = TextEditingController();
  final _toController = TextEditingController();

  /// Lo que hay elegido en «Médico» y «Especialidad», incluido lo que se
  /// seleccionó solo (ver [doctorSpecialtyFields]).
  int? _doctorId;
  int? _specialtyId;
  DateTime? _fromDate;
  DateTime? _toDate;
  List<Shift> _shifts = const [];
  final List<int> _selected = [];
  bool _sending = false;
  bool _loading = false;
  String? _notice;

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  /// Cada pedido de búsqueda tiene su número: «Limpiar» (o una búsqueda
  /// nueva) invalida el que está en camino y su respuesta se descarta.
  int _generation = 0;

  DoctorSpecialtyFields _fields({int? doctorId, int? specialtyId}) {
    return doctorSpecialtyFields(
      catalog: ref.read(specialtiesProvider).value ?? const [],
      doctors: ref.read(doctorsProvider).value ?? const <Doctor>[],
      doctorId: doctorId,
      specialtyId: specialtyId,
    );
  }

  /// Se eligió algo en un desplegable: se guarda lo elegido junto con lo que
  /// quedó seleccionado solo en el otro.
  void _choose({int? doctorId, int? specialtyId}) {
    final fields = _fields(doctorId: doctorId, specialtyId: specialtyId);
    setState(() {
      _doctorId = fields.doctorId;
      _specialtyId = fields.specialtyId;
    });
  }

  /// Deja la pantalla como recién abierta: sin médico, especialidad ni
  /// fechas, sin bloqueos y sin resultados ni mensajes de una búsqueda
  /// anterior.
  void _clear() {
    _generation++;
    _fromController.clear();
    _toController.clear();
    setState(() {
      _doctorId = null;
      _specialtyId = null;
      _fromDate = null;
      _toDate = null;
      _shifts = const [];
      _selected.clear();
      _loading = false;
      _notice = null;
    });
  }

  Future<void> _search() async {
    final from = parseUiDate(_fromController.text.trim());
    final to = parseUiDate(_toController.text.trim());
    if (_doctorId == null ||
        _specialtyId == null ||
        from == null ||
        to == null) {
      setState(() {
        _loading = false;
        _shifts = const [];
        _selected.clear();
        _notice = _missingSearchFields;
      });
      return;
    }
    final today = UruguayTime.today();
    if (to.isBefore(today)) {
      setState(() {
        _loading = false;
        _fromDate = from;
        _toDate = to;
        _shifts = const [];
        _selected.clear();
        _notice = _emptySuspendedSearch;
      });
      return;
    }
    final requestFrom = from.isBefore(today) ? today : from;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _notice = null;
      _shifts = const [];
      _selected.clear();
    });
    try {
      final repository = await ref.read(shiftRepositoryProvider.future);
      final shifts = <Shift>[];
      var pageNumber = 0;
      while (mounted) {
        final page = await repository.listShifts(
          ShiftFilters(
            doctorId: _doctorId,
            specialtyId: _specialtyId,
            fromDate: requestFrom,
            toDate: to,
            state: ShiftState.suspended,
            page: pageNumber,
            size: 100,
          ),
        );
        shifts.addAll(page.items.where((shift) => !shift.date.isBefore(today)));
        if (!page.hasNext || page.items.isEmpty) break;
        pageNumber++;
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _fromDate = requestFrom;
        _toDate = to;
        _shifts = shifts;
        _notice = shifts.isEmpty ? _emptySuspendedSearch : null;
        _selected.removeWhere((id) => !_shifts.any((shift) => shift.id == id));
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _shifts = const [];
        _selected.clear();
        _notice = apiMessageOf(error);
      });
    }
  }

  void _toggle(int id, bool selected) {
    setState(() {
      if (selected) {
        if (!_selected.contains(id)) _selected.add(id);
      } else {
        _selected.remove(id);
      }
    });
  }

  void _selectAll() {
    final allSelected =
        _shifts.isNotEmpty &&
        _shifts.every((shift) => _selected.contains(shift.id));
    setState(() {
      _selected.clear();
      if (!allSelected) {
        _selected.addAll(_shifts.map((shift) => shift.id));
      }
    });
  }

  void _openDialog() {
    // El navegador de la rama queda debajo del menú. El diálogo va al raíz,
    // como showDialog, para que la barrera tape la navegación. No usamos
    // showDialog: envuelve el diálogo en otro PopScope que lo cierra igual.
    Navigator.of(context, rootNavigator: true).push(
      DialogRoute<void>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              return PopScope(
                canPop: !_sending,
                child: AlertDialog(
                  content: const Text(_cancelledAppointmentsWarning),
                  actions: [
                    TextButton(
                      onPressed: _sending
                          ? null
                          : () => Navigator.of(dialogContext).pop(),
                      child: const Text('No rehabilitar'),
                    ),
                    TextButton(
                      onPressed: _sending
                          ? null
                          : () => _confirm(dialogContext, setDialogState),
                      child: const Text('Volver a habilitar'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// El diálogo sigue abierto hasta el próximo frame, así el segundo toque
  /// llega al botón. [_sending] se prende en el acto y ese toque no llama
  /// de nuevo. En el frame siguiente los dos botones quedan apagados hasta
  /// que termina el pedido.
  void _confirm(BuildContext dialogContext, StateSetter setDialogState) {
    if (_sending) return;
    setDialogState(() => _sending = true);
    final selected = List<int>.of(_selected);
    final doctorId = _doctorId!;
    final specialtyId = _specialtyId!;
    final fromDate = _fromDate!;
    final toDate = _toDate!;
    WidgetsBinding.instance
      ..scheduleFrame()
      ..addPostFrameCallback((_) async {
        try {
          final repository = await ref.read(
            reinstatementRepositoryProvider.future,
          );
          final result = await repository.reinstate(
            ShiftReinstatement(
              doctorId: doctorId,
              specialtyId: specialtyId,
              fromDate: fromDate,
              toDate: toDate,
              shiftIds: selected,
            ),
          );
          if (!mounted) return;
          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          await _search();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_reinstatedNotice(result.shifts.length))),
          );
        } catch (error) {
          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          if (!mounted) return;
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(apiMessageOf(error))));
        } finally {
          if (mounted) setState(() => _sending = false);
        }
      });
  }

  @override
  Widget build(BuildContext context) {
    final doctors = ref.watch(doctorsProvider).value ?? const <Doctor>[];
    final specialties = ref.watch(specialtiesProvider).value ?? const [];
    final fields = doctorSpecialtyFields(
      catalog: specialties,
      doctors: doctors,
      doctorId: _doctorId,
      specialtyId: _specialtyId,
    );
    // Los desplegables toman `initialValue` solo al crearse: la clave cambia
    // con lo elegido y con los bloqueos para que lo que se ve siga a las
    // variables.
    final fieldsKey =
        '${fields.doctorId}-${fields.specialtyId}-'
        '${fields.doctorLocked}-${fields.specialtyLocked}';
    return Scaffold(
      appBar: AppBar(title: const Text('Rehabilitar fechas')),
      body: CenteredContent(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KeyedSubtree(
              key: ValueKey('reinstate-doctor-$fieldsKey'),
              child: DropdownButtonFormField<int?>(
                key: const Key('reinstate-doctor'),
                initialValue: fields.doctorId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Médico'),
                hint: const Text('Elegí'),
                items: [
                  for (final doctor in fields.doctorOptions)
                    DropdownMenuItem(
                      value: doctor.id,
                      child: Text(doctor.fullName),
                    ),
                ],
                onChanged: fields.doctorLocked
                    ? null
                    : (value) => _choose(
                        doctorId: value,
                        specialtyId: fields.specialtyId,
                      ),
              ),
            ),
            const SizedBox(height: 12),
            KeyedSubtree(
              key: ValueKey('reinstate-specialty-$fieldsKey'),
              child: DropdownButtonFormField<int?>(
                key: const Key('reinstate-specialty'),
                initialValue: fields.specialtyId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Especialidad'),
                hint: const Text('Elegí'),
                items: [
                  for (final specialty in fields.specialtyOptions)
                    DropdownMenuItem(
                      value: specialty.id,
                      child: Text(specialty.name),
                    ),
                ],
                onChanged: fields.specialtyLocked
                    ? null
                    : (value) => _choose(
                        doctorId: fields.doctorId,
                        specialtyId: value,
                      ),
              ),
            ),
            const SizedBox(height: 12),
            UiDateField(
              controller: _fromController,
              label: 'Desde',
              pickerHelpText: 'Fecha desde',
              pickerTooltip: 'Elegir la fecha desde',
              firstDate: kShiftDatePickerFirstDate,
              lastDate: kShiftDatePickerLastDate,
            ),
            const SizedBox(height: 12),
            UiDateField(
              controller: _toController,
              label: 'Hasta',
              pickerHelpText: 'Fecha hasta',
              pickerTooltip: 'Elegir la fecha hasta',
              firstDate: kShiftDatePickerFirstDate,
              lastDate: kShiftDatePickerLastDate,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _search,
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar'),
                ),
                OutlinedButton.icon(
                  onPressed: _clear,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Limpiar'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_notice != null)
              Text(_notice!)
            else ...[
              if (_shifts.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _selectAll,
                    child: const Text('Seleccionar todas'),
                  ),
                ),
              for (final shift in _shifts)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _selected.contains(shift.id),
                      onChanged: (value) => _toggle(shift.id, value ?? false),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatUiDate(shift.date)),
                          Text(_shiftSchedule(shift)),
                          Text(shift.clinic.name),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _selected.isEmpty ? null : _openDialog,
              child: const Text('Rehabilitar turnos'),
            ),
          ],
        ),
      ),
    );
  }
}
