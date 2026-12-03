import '../../../core/utils/uruguay_time.dart';
import 'schedule_entry.dart';

/// Qué mostrar en la agenda del funcionario para cancelar una consulta.
enum CancelOffer {
  /// No es una consulta agendada: la pantalla no cambia nada.
  none,

  /// Ofrecer el botón «Cancelar».
  cancel,

  /// La consulta ya empezó: «Ya empezó», sin botón.
  started,

  /// Todavía no empezó pero el servidor dice que ya no se puede cancelar:
  /// «Fuera de plazo», sin botón.
  outsideWindow,
}

/// Decide qué ofrecer para [entry] con el instante [now].
///
/// Solo las consultas `AGENDADA` cambian. Si el inicio (fecha y hora de
/// Uruguay) no es posterior a [now], ya empezó, aunque el servidor diga que
/// se puede cancelar. Si no empezó, manda `cancelable` del servidor: `false`
/// es fuera de plazo; `true` o ausente, se ofrece cancelar. El plazo de
/// anticipación no se copia acá: es del servidor y es configurable.
CancelOffer canCancelOffer(ScheduleEntry entry, DateTime now) {
  if (entry.status != 'AGENDADA') return CancelOffer.none;
  final start = UruguayTime.fromUruguay(
    entry.date,
    entry.startMinutes ~/ 60,
    entry.startMinutes % 60,
  );
  if (!start.isAfter(now)) return CancelOffer.started;
  if (entry.cancelable == false) return CancelOffer.outsideWindow;
  return CancelOffer.cancel;
}
