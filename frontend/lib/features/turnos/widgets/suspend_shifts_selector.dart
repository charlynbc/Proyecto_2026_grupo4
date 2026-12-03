import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/ui_date.dart';
import '../../../core/widgets/ui_date_field.dart';
import '../doctor_specialty_fields.dart';
import '../models/doctor.dart';
import '../models/shift_date_range.dart';
import '../models/suspension_filter.dart';
import '../providers/doctors_provider.dart';
import '../providers/suspend_shifts_controller.dart';
import '../providers/suspension_clock_provider.dart';

const String _invalidRangeMessage =
    'La fecha "Desde" no puede ser posterior a la fecha "Hasta".';

/// Lo que se elige para buscar las fechas a suspender (RF-14): médico,
/// especialidad (una de las del médico) y rango de fechas. "Desde" arranca en
/// hoy y, al buscar, se muestra ya ajustado a hoy si era anterior.
class SuspendShiftsSelector extends ConsumerStatefulWidget {
  const SuspendShiftsSelector({super.key});

  @override
  ConsumerState<SuspendShiftsSelector> createState() =>
      _SuspendShiftsSelectorState();
}

class _SuspendShiftsSelectorState extends ConsumerState<SuspendShiftsSelector> {
  late final TextEditingController _fromController;
  final TextEditingController _toController = TextEditingController();
  int? _doctorId;
  int? _specialtyId;
  String? _rangeError;

  @override
  void initState() {
    super.initState();
    _fromController = TextEditingController(
      text: formatUiDate(ref.read(suspensionClockProvider)()),
    );
  }

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  DoctorSpecialtyFields _fields({int? doctorId, int? specialtyId}) {
    final doctors = ref.read(doctorsProvider).value ?? const <Doctor>[];
    return doctorSpecialtyFields(
      catalog: catalogFromDoctors(doctors),
      doctors: doctors,
      doctorId: doctorId,
      specialtyId: specialtyId,
    );
  }

  /// Se eligió algo en un desplegable: se guarda junto con lo que quedó
  /// seleccionado solo en el otro.
  void _choose({int? doctorId, int? specialtyId}) {
    final fields = _fields(doctorId: doctorId, specialtyId: specialtyId);
    setState(() {
      _doctorId = fields.doctorId;
      _specialtyId = fields.specialtyId;
    });
  }

  /// Deja el formulario como recién abierto y descarta lo buscado.
  void _clear() {
    ref.read(suspendShiftsControllerProvider.notifier).reset();
    _fromController.text = formatUiDate(ref.read(suspensionClockProvider)());
    _toController.clear();
    setState(() {
      _doctorId = null;
      _specialtyId = null;
      _rangeError = null;
    });
  }

  void _search() {
    // Tocar "Buscar" no mueve el foco del campo de fecha: se lo suelta acá
    // para que el campo muestre su error si la fecha quedó a medias.
    FocusScope.of(context).unfocus();

    final from = parseUiDate(_fromController.text.trim());
    final to = parseUiDate(_toController.text.trim());
    final fields = _fields(doctorId: _doctorId, specialtyId: _specialtyId);
    final doctorId = fields.doctorId;
    final specialtyId = fields.specialtyId;
    if (doctorId == null || specialtyId == null || from == null || to == null) {
      return;
    }
    if (from.isAfter(to)) {
      setState(() => _rangeError = _invalidRangeMessage);
      return;
    }
    setState(() => _rangeError = null);

    ref
        .read(suspendShiftsControllerProvider.notifier)
        .setFilter(
          SuspensionFilter(
            doctorId: doctorId,
            specialtyId: specialtyId,
            fromDate: from,
            toDate: to,
          ),
        );
    // Se muestra el "desde" que quedó vigente (ajustado a hoy).
    final applied = ref.read(suspendShiftsControllerProvider).filter;
    if (applied != null) _fromController.text = formatUiDate(applied.fromDate);
  }

  @override
  Widget build(BuildContext context) {
    final doctors = ref.watch(doctorsProvider).value ?? const <Doctor>[];
    final today = ref.watch(suspensionClockProvider);
    final fields = doctorSpecialtyFields(
      catalog: catalogFromDoctors(doctors),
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
    // Con la vista previa o la confirmación en curso, buscar de nuevo
    // cambiaría la lista debajo del diálogo que se está por mostrar.
    final busy = ref.watch(
      suspendShiftsControllerProvider.select(
        (s) => s.phase != SuspendPhase.idle,
      ),
    );
    final canSearch =
        !busy &&
        fields.doctorId != null &&
        fields.specialtyId != null &&
        parseUiDate(_fromController.text.trim()) != null &&
        parseUiDate(_toController.text.trim()) != null;

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        SizedBox(
          width: 240,
          child: KeyedSubtree(
            key: ValueKey('suspend-doctor-$fieldsKey'),
            child: DropdownButtonFormField<int?>(
              key: const Key('suspend-doctor'),
              initialValue: fields.doctorId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Médico'),
              hint: const Text('Elegí'),
              items: [
                for (final d in fields.doctorOptions)
                  DropdownMenuItem(value: d.id, child: Text(d.fullName)),
              ],
              onChanged: fields.doctorLocked
                  ? null
                  : (value) => _choose(
                      doctorId: value,
                      specialtyId: fields.specialtyId,
                    ),
            ),
          ),
        ),
        SizedBox(
          width: 240,
          child: KeyedSubtree(
            key: ValueKey('suspend-specialty-$fieldsKey'),
            child: DropdownButtonFormField<int?>(
              key: const Key('suspend-specialty'),
              initialValue: fields.specialtyId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Especialidad'),
              hint: const Text('Elegí'),
              items: [
                for (final s in fields.specialtyOptions)
                  DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: fields.specialtyLocked
                  ? null
                  : (value) =>
                        _choose(doctorId: fields.doctorId, specialtyId: value),
            ),
          ),
        ),
        SizedBox(
          width: 220,
          child: UiDateField(
            controller: _fromController,
            label: 'Desde',
            pickerHelpText: 'Fecha desde',
            pickerTooltip: 'Elegir la fecha desde',
            firstDate: today(),
            lastDate: kShiftDatePickerLastDate,
            today: today,
            onChanged: (_) => setState(() => _rangeError = null),
          ),
        ),
        SizedBox(
          width: 220,
          child: UiDateField(
            controller: _toController,
            label: 'Hasta',
            pickerHelpText: 'Fecha hasta',
            pickerTooltip: 'Elegir la fecha hasta',
            firstDate: today(),
            lastDate: kShiftDatePickerLastDate,
            today: today,
            initialPickerDate: () => parseUiDate(_fromController.text),
            // El único error que pone el selector: el rango entre las dos
            // fechas, que ningún campo puede saber por sí solo.
            errorText: _rangeError,
            onChanged: (_) => setState(() => _rangeError = null),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton.icon(
            key: const Key('suspend-search'),
            onPressed: canSearch ? _search : null,
            icon: const Icon(Icons.search),
            label: const Text('Buscar'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton.icon(
            key: const Key('clear-suspension-filters'),
            onPressed: busy ? null : _clear,
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: const Text('Limpiar'),
          ),
        ),
      ],
    );
  }
}
