package uy.edu.proyecto.backend.notificacion;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;

import com.google.firebase.messaging.AndroidConfig;

/**
 * Como se entrega un aviso push en Android: canal, prioridad y cuanto tiempo
 * lo guarda FCM si el dispositivo esta apagado o sin conexion (TTL).
 *
 * El recordatorio vence cuando empieza la consulta: su TTL es el tiempo que
 * falta hasta ese momento, con un minimo de 5 minutos (nunca cero ni negativo,
 * aunque la consulta ya haya empezado) y un maximo de 28 dias (el limite de
 * FCM). Los demas avisos (y un tipo desconocido o nulo) duran 7 dias. Todos
 * con prioridad alta.
 */
public record PoliticaAndroidAviso(String canal, AndroidConfig.Priority prioridad, long ttlMilisegundos) {

    /**
     * Id del canal de notificaciones de Android. La app (frontend) tiene que
     * crear un canal con este mismo id: si cambia aca, cambia alla.
     */
    public static final String CANAL_AVISOS = "avisos_consultas";

    private static final Duration TTL_MINIMO_RECORDATORIO = Duration.ofMinutes(5);
    private static final Duration TTL_MAXIMO = Duration.ofDays(28);
    private static final Duration TTL_GENERAL = Duration.ofDays(7);

    /**
     * @param inicioConsulta cuando empieza la consulta; solo lo usa el recordatorio
     *                       (sin inicio, un recordatorio dura como los demas avisos).
     * @param clock          la hora de ahora, de la que depende el tiempo que falta.
     */
    public static PoliticaAndroidAviso de(String tipo, Instant inicioConsulta, Clock clock) {
        Duration ttl = "RECORDATORIO".equals(tipo) && inicioConsulta != null
                ? ttlDelRecordatorio(inicioConsulta, clock)
                : TTL_GENERAL;
        return new PoliticaAndroidAviso(CANAL_AVISOS, AndroidConfig.Priority.HIGH, ttl.toMillis());
    }

    /** Lo que falta hasta el inicio, en segundos enteros (FCM los usa), entre el minimo y el maximo. */
    private static Duration ttlDelRecordatorio(Instant inicioConsulta, Clock clock) {
        Duration falta = Duration.between(clock.instant(), inicioConsulta);
        Duration enSegundos = Duration.ofSeconds(falta.getSeconds());
        if (enSegundos.compareTo(TTL_MINIMO_RECORDATORIO) < 0) {
            return TTL_MINIMO_RECORDATORIO;
        }
        return enSegundos.compareTo(TTL_MAXIMO) > 0 ? TTL_MAXIMO : enSegundos;
    }
}
