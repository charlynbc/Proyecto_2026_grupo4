package uy.edu.proyecto.backend.usuario;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZoneOffset;

import org.junit.jupiter.api.Test;

import uy.edu.proyecto.backend.usuario.FechaNacimiento.Resultado;

class FechaNacimientoTest {

    // 12:00 UTC del 04/11/2026 son las 09:00 en Montevideo: hoy es 2026-11-04.
    private final Clock clock = Clock.fixed(
            Instant.parse("2026-11-04T12:00:00Z"),
            ZoneId.of("America/Montevideo"));

    @Test
    void hoyEsValida() {
        assertEquals(Resultado.VALIDA,
                FechaNacimiento.validar(LocalDate.of(2026, 11, 4), clock));
    }

    @Test
    void mananaEsFutura() {
        assertEquals(Resultado.FUTURA,
                FechaNacimiento.validar(LocalDate.of(2026, 11, 5), clock));
    }

    @Test
    void ayerEsValida() {
        assertEquals(Resultado.VALIDA,
                FechaNacimiento.validar(LocalDate.of(2026, 11, 3), clock));
    }

    @Test
    void elPrimeroDeEneroDe1900EsValida() {
        assertEquals(Resultado.VALIDA,
                FechaNacimiento.validar(LocalDate.of(1900, 1, 1), clock));
    }

    @Test
    void el31DeDiciembreDe1899EsAnterior() {
        assertEquals(Resultado.ANTERIOR_A_1900,
                FechaNacimiento.validar(LocalDate.of(1899, 12, 31), clock));
    }

    @Test
    void hoyEsLaFechaDeMontevideoAunqueElRelojEstEnUtc() {
        // 01:00 UTC del 05/11/2026 son las 22:00 del 04/11 en Montevideo.
        Clock enUtc = Clock.fixed(
                Instant.parse("2026-11-05T01:00:00Z"), ZoneOffset.UTC);

        assertEquals(Resultado.VALIDA,
                FechaNacimiento.validar(LocalDate.of(2026, 11, 4), enUtc));
        assertEquals(Resultado.FUTURA,
                FechaNacimiento.validar(LocalDate.of(2026, 11, 5), enUtc));
    }
}
