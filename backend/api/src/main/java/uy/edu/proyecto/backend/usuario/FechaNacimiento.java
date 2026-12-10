package uy.edu.proyecto.backend.usuario;

import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneId;

/**
 * Rango de una fecha de nacimiento: no puede ser futura (se compara con la
 * fecha de hoy en America/Montevideo) ni anterior al 01/01/1900. Hoy y el
 * 01/01/1900 se aceptan.
 */
public final class FechaNacimiento {

    public enum Resultado { VALIDA, FUTURA, ANTERIOR_A_1900 }

    public static final LocalDate MINIMA = LocalDate.of(1900, 1, 1);

    private static final ZoneId MONTEVIDEO = ZoneId.of("America/Montevideo");

    private FechaNacimiento() {
    }

    /** Mensaje de rechazo para el alta y la carga CSV; null si es valida. */
    public static String mensaje(Resultado resultado) {
        return switch (resultado) {
            case VALIDA -> null;
            case FUTURA -> "La fecha de nacimiento no puede ser futura";
            case ANTERIOR_A_1900 ->
                    "La fecha de nacimiento no puede ser anterior al 01/01/1900";
        };
    }

    public static Resultado validar(LocalDate fecha, Clock clock) {
        if (fecha.isBefore(MINIMA)) {
            return Resultado.ANTERIOR_A_1900;
        }
        if (fecha.isAfter(LocalDate.now(clock.withZone(MONTEVIDEO)))) {
            return Resultado.FUTURA;
        }
        return Resultado.VALIDA;
    }
}
