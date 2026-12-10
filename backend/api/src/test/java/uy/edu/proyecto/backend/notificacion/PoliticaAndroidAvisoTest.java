package uy.edu.proyecto.backend.notificacion;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;

import com.google.firebase.messaging.AndroidConfig;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

/**
 * Canal, prioridad y TTL del aviso push en Android, con los valores escritos a
 * mano. El TTL del recordatorio es el tiempo que falta hasta el inicio de la
 * consulta, con un minimo de 5 minutos y un maximo de 28 dias; los demas tipos
 * duran 7 dias.
 */
class PoliticaAndroidAvisoTest {

    private static final Instant AHORA = Instant.parse("2026-11-03T13:00:00Z");
    private static final Clock RELOJ = Clock.fixed(AHORA, ZoneId.of("America/Montevideo"));

    private static final long CINCO_MINUTOS_MS = 300_000L;
    private static final long VEINTIOCHO_DIAS_MS = 2_419_200_000L;
    private static final long SIETE_DIAS_MS = 604_800_000L;

    private static long ttlRecordatorio(Instant inicio) {
        return PoliticaAndroidAviso.de("RECORDATORIO", inicio, RELOJ).ttlMilisegundos();
    }

    @Test
    void elCanalEsAvisosConsultas() {
        assertEquals("avisos_consultas", PoliticaAndroidAviso.CANAL_AVISOS);
    }

    @Test
    void elRecordatorioUsaCanalYPrioridadAlta() {
        PoliticaAndroidAviso politica = PoliticaAndroidAviso.de(
                "RECORDATORIO", AHORA.plusSeconds(3_600), RELOJ);

        assertEquals("avisos_consultas", politica.canal());
        assertEquals(AndroidConfig.Priority.HIGH, politica.prioridad());
    }

    @Test
    void unaConsultaDentroDe24HorasVence24HorasDespues() {
        assertEquals(86_400_000L, ttlRecordatorio(AHORA.plusSeconds(24 * 3_600)));
    }

    @Test
    void unaConsultaDentroDe1HoraVence1HoraDespues() {
        assertEquals(3_600_000L, ttlRecordatorio(AHORA.plusSeconds(3_600)));
    }

    @Test
    void unaConsultaDentroDe48HorasVence48HorasDespues() {
        assertEquals(172_800_000L, ttlRecordatorio(AHORA.plusSeconds(48 * 3_600)));
    }

    @Test
    void unaConsultaDentroDe2MinutosUsaElMinimoDe5Minutos() {
        assertEquals(CINCO_MINUTOS_MS, ttlRecordatorio(AHORA.plusSeconds(120)));
    }

    @Test
    void unaConsultaDentroDeExactamente5MinutosUsaElMinimo() {
        assertEquals(CINCO_MINUTOS_MS, ttlRecordatorio(AHORA.plusSeconds(300)));
    }

    @Test
    void unaConsultaDentroDe5MinutosYUnSegundoNoSubeElMinimo() {
        assertEquals(301_000L, ttlRecordatorio(AHORA.plusSeconds(301)));
    }

    @Test
    void unaConsultaQueEmpiezaAhoraUsaElMinimo() {
        assertEquals(CINCO_MINUTOS_MS, ttlRecordatorio(AHORA));
    }

    @Test
    void unaConsultaYaIniciadaUsaElMinimoYNuncaUnTtlNegativo() {
        assertEquals(CINCO_MINUTOS_MS, ttlRecordatorio(AHORA.minusSeconds(3_600)));
    }

    @Test
    void unaConsultaDentroDe40DiasUsaElMaximoDe28Dias() {
        assertEquals(VEINTIOCHO_DIAS_MS, ttlRecordatorio(AHORA.plusSeconds(40 * 86_400L)));
    }

    @Test
    void unaConsultaDentroDeExactamente28DiasUsaElMaximo() {
        assertEquals(VEINTIOCHO_DIAS_MS, ttlRecordatorio(AHORA.plusSeconds(28 * 86_400L)));
    }

    @Test
    void unaConsultaDentroDe28DiasYUnSegundoNoPasaElMaximo() {
        assertEquals(VEINTIOCHO_DIAS_MS, ttlRecordatorio(AHORA.plusSeconds(28 * 86_400L + 1)));
    }

    @Test
    void elTtlSeTruncaASegundosEnteros() {
        Clock conMilis = Clock.fixed(
                Instant.parse("2026-11-03T13:00:00.500Z"), ZoneId.of("America/Montevideo"));

        // Faltan 3599,5 segundos: el TTL es de 3599 segundos.
        assertEquals(3_599_000L, PoliticaAndroidAviso
                .de("RECORDATORIO", Instant.parse("2026-11-03T14:00:00Z"), conMilis)
                .ttlMilisegundos());
    }

    @Test
    void unRecordatorioSinInicioDeConsultaUsaSieteDias() {
        assertEquals(SIETE_DIAS_MS,
                PoliticaAndroidAviso.de("RECORDATORIO", null, RELOJ).ttlMilisegundos());
    }

    @ParameterizedTest
    @CsvSource({
            "AGENDA",
            "CANCELACION",
            "SUSPENSION",
            "HISTORIA_ACTUALIZADA"
    })
    void losDemasTiposUsanCanalPrioridadAltaYSieteDiasSinImportarElInicio(String tipo) {
        for (Instant inicio : new Instant[] {
                AHORA.plusSeconds(3_600), AHORA.minusSeconds(3_600), AHORA.plusSeconds(40 * 86_400L), null}) {
            PoliticaAndroidAviso politica = PoliticaAndroidAviso.de(tipo, inicio, RELOJ);

            assertEquals("avisos_consultas", politica.canal());
            assertEquals(AndroidConfig.Priority.HIGH, politica.prioridad());
            assertEquals(SIETE_DIAS_MS, politica.ttlMilisegundos());
        }
    }

    @Test
    void unTipoDesconocidoUsaCanalPrioridadAltaYSieteDias() {
        PoliticaAndroidAviso politica = PoliticaAndroidAviso.de(
                "OTRO_TIPO", AHORA.plusSeconds(3_600), RELOJ);

        assertEquals("avisos_consultas", politica.canal());
        assertEquals(AndroidConfig.Priority.HIGH, politica.prioridad());
        assertEquals(SIETE_DIAS_MS, politica.ttlMilisegundos());
    }

    @Test
    void unTipoNuloUsaCanalPrioridadAltaYSieteDias() {
        PoliticaAndroidAviso politica = PoliticaAndroidAviso.de(
                null, AHORA.plusSeconds(3_600), RELOJ);

        assertEquals("avisos_consultas", politica.canal());
        assertEquals(AndroidConfig.Priority.HIGH, politica.prioridad());
        assertEquals(SIETE_DIAS_MS, politica.ttlMilisegundos());
    }

    @Test
    void elTipoEnMinusculasNoEsElRecordatorio() {
        assertEquals(SIETE_DIAS_MS, PoliticaAndroidAviso
                .de("recordatorio", AHORA.plusSeconds(3_600), RELOJ).ttlMilisegundos());
    }
}
