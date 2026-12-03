import '../../../core/utils/uruguay_time.dart';
import 'schedule_entry.dart';

/// Si la agenda del funcionario ofrece el botón «Cancelar» para [entry] con el
/// instante [now].
///
/// Se ofrece si y solo si la consulta está `AGENDADA`, todavía no empezó y el
/// servidor no dijo que ya no se puede cancelar. El inicio es la fecha y la
/// hora de inicio en hora de Uruguay: si no es posterior a [now], ya empezó,
/// aunque el servidor diga que se puede cancelar. `cancelable` en `true` o
/// ausente ofrece cancelar; en `false`, no. El plazo de anticipación no se
/// copia acá: es del servidor y es configurable. Cuando no se ofrece no se
/// muestra nada en su lugar.
bool canOfferCancel(ScheduleEntry entry, DateTime now) {
  if (entry.status != 'AGENDADA') return false;
  final start = UruguayTime.fromUruguay(
    entry.date,
    entry.startMinutes ~/ 60,
    entry.startMinutes % 60,
  );
  if (!start.isAfter(now)) return false;
  return entry.cancelable != false;
}
