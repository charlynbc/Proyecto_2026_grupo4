package uy.edu.proyecto.backend.estadistica;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.Test;

import uy.edu.proyecto.backend.exception.ApiException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class EstadisticaConsultaServiceTest {

    private static final ZoneId MONTEVIDEO = ZoneId.of("America/Montevideo");

    private final EstadisticaConsultaRepository repository = mock(EstadisticaConsultaRepository.class);

    private EstadisticaConsultaService servicioA(String instanteUtc) {
        return new EstadisticaConsultaService(
                repository, Clock.fixed(Instant.parse(instanteUtc), MONTEVIDEO));
    }

    @Test
    void sinParametrosUsaElMesEnCursoYLaFechaDeHoyEnMontevideo() {
        LocalDate desde = LocalDate.parse("2026-10-01");
        LocalDate hasta = LocalDate.parse("2026-10-31");
        when(repository.contarPorEstado(desde, hasta, LocalDate.parse("2026-10-15"))).thenReturn(Map.of());

        EstadisticaConsultaResponse r = servicioA("2026-10-15T12:00:00Z").calcular(null, null);

        assertEquals(desde, r.desde());
        assertEquals(hasta, r.hasta());
    }

    @Test
    void sinAgruparPorLaRespuestaEsLaDeSiempreYElDeDosArgumentosDelegaEnElDeTres() {
        LocalDate desde = LocalDate.parse("2026-10-01");
        LocalDate hasta = LocalDate.parse("2026-10-31");
        when(repository.contarPorEstado(desde, hasta, LocalDate.parse("2026-10-15"))).thenReturn(Map.of());

        EstadisticaConsultaResponse conTres = servicioA("2026-10-15T12:00:00Z").calcular(null, null, null);
        EstadisticaConsultaResponse conDos = servicioA("2026-10-15T12:00:00Z").calcular(null, null);

        assertEquals(conDos, conTres);
        assertNull(conTres.agruparPor());
        assertNull(conTres.items());
    }

    @Test
    void unAgruparPorInvalidoSeRechazaSinConsultarLaBase() {
        EstadisticaConsultaService servicio = servicioA("2026-10-15T12:00:00Z");

        for (String invalido : new String[] {"otro", "ESPECIALIDADES", "medico;fecha"}) {
            ApiException e = assertThrows(ApiException.class,
                    () -> servicio.calcular(null, null, invalido), invalido);
            assertEquals("VALIDACION", e.getCode());
            assertEquals("agruparPor debe ser ESPECIALIDAD, MEDICO, CONSULTORIO o FECHA", e.getMessage());
        }
        verifyNoInteractions(repository);
    }

    @Test
    void unAgruparPorVacioOEnBlancoEquivaleAAusenteYNoAgrupa() {
        when(repository.contarPorEstado(
                LocalDate.parse("2026-10-01"), LocalDate.parse("2026-10-31"), LocalDate.parse("2026-10-15")))
                .thenReturn(Map.of());

        for (String vacio : new String[] {"", "   "}) {
            EstadisticaConsultaResponse r = servicioA("2026-10-15T12:00:00Z").calcular(null, null, vacio);
            assertNull(r.agruparPor());
            assertNull(r.items());
        }
    }

    private static EstadisticaConsultaResponse.Item item(Long id, String nombre, long agendada, long atendida) {
        Map<String, Long> estados = new java.util.LinkedHashMap<>();
        for (String estado : EstadisticaConsultaService.ESTADOS) {
            estados.put(estado, 0L);
        }
        estados.put("AGENDADA", agendada);
        estados.put("ATENDIDA", atendida);
        return new EstadisticaConsultaResponse.Item(id, nombre, null, null, null, estados, agendada + atendida);
    }

    @Test
    void conAgruparPorAgregaAgruparPorEnMayusculasEItemsSinTocarLosTotales() {
        LocalDate desde = LocalDate.parse("2026-10-01");
        LocalDate hasta = LocalDate.parse("2026-10-31");
        LocalDate hoy = LocalDate.parse("2026-10-15");
        when(repository.contarPorEstado(desde, hasta, hoy)).thenReturn(Map.of("AGENDADA", 4L, "ATENDIDA", 6L));
        List<EstadisticaConsultaResponse.Item> filas = List.of(item(3L, "Cardiologia", 3, 4), item(5L, "Pediatria", 1, 2));
        when(repository.contarPorGrupo(desde, hasta, hoy, AgrupacionConsulta.ESPECIALIDAD)).thenReturn(filas);

        EstadisticaConsultaResponse r = servicioA("2026-10-15T12:00:00Z").calcular(null, null, " especialidad ");

        assertEquals("ESPECIALIDAD", r.agruparPor());
        assertEquals(filas, r.items());
        assertEquals(10, r.totalConsultas());
        assertEquals(4L, r.estados().get("AGENDADA"));
        verify(repository).contarPorEstado(desde, hasta, hoy);
    }

    @Test
    void sinAgruparPorNoSePideElDesgloseALaBase() {
        when(repository.contarPorEstado(
                LocalDate.parse("2026-10-01"), LocalDate.parse("2026-10-31"), LocalDate.parse("2026-10-15")))
                .thenReturn(Map.of());

        servicioA("2026-10-15T12:00:00Z").calcular(null, null, null);

        verify(repository, org.mockito.Mockito.never()).contarPorGrupo(
                org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any(),
                org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
    }

    @Test
    void sinAgruparPorElJsonNoTraeAgruparPorNiItemsYConservaElNullDelPorcentaje() throws Exception {
        EstadisticaConsultaResponse r = armar(Map.of());
        String json = new tools.jackson.databind.ObjectMapper().writeValueAsString(r);

        assertFalse(json.contains("agruparPor"));
        assertFalse(json.contains("items"));
        assertTrue(json.contains("\"porcentajeCancelacion\":null"));
        assertEquals("{\"desde\":\"2026-03-01\",\"hasta\":\"2026-03-31\",\"estados\":{\"AGENDADA\":0,\"ATENDIDA\":0,"
                + "\"CANCELADA_SOCIO\":0,\"CANCELADA_INSTITUCION\":0,\"NO_ASISTIO\":0,\"NO_ATENDIDA\":0,"
                + "\"NO_SE_PRESENTO\":0},\"totalConsultas\":0,\"canceladasPorSocio\":0,"
                + "\"porcentajeCancelacion\":null,\"porcentajeCancelacionTexto\":\"Sin datos\"}", json);
    }

    @Test
    void conAgruparPorElJsonTraeLosItemsConLosCamposQueNoAplicanEnNull() throws Exception {
        EstadisticaConsultaResponse r = armar(Map.of("AGENDADA", 3L))
                .conDesglose("ESPECIALIDAD", List.of(item(3L, "Cardiologia", 3, 0)));
        String json = new tools.jackson.databind.ObjectMapper().writeValueAsString(r);

        assertTrue(json.contains("\"agruparPor\":\"ESPECIALIDAD\""));
        assertTrue(json.contains("\"items\":[{\"id\":3,\"nombre\":\"Cardiologia\",\"apellido\":null,"
                + "\"ubicacion\":null,\"fecha\":null,\"estados\":{\"AGENDADA\":3,\"ATENDIDA\":0,"
                + "\"CANCELADA_SOCIO\":0,\"CANCELADA_INSTITUCION\":0,\"NO_ASISTIO\":0,\"NO_ATENDIDA\":0,"
                + "\"NO_SE_PRESENTO\":0},\"total\":3}]"));
        assertTrue(json.endsWith("}]}"));
    }

    @Test
    void laValidacionDeAgruparPorVaAntesQueLaDeLasFechasDeLaBase() {
        EstadisticaConsultaService servicio = servicioA("2026-10-15T12:00:00Z");

        assertThrows(ApiException.class, () -> servicio.calcular("2026-03-01", "2026-03-31", "otro"));
        verifyNoInteractions(repository);
    }

    @Test
    void elDiaDeHoySeCalculaEnMontevideoYNoEnUtc() {
        // 2026-11-01T01:30Z sigue siendo 31 de octubre en Montevideo: ese dia aun no termino.
        when(repository.contarPorEstado(
                LocalDate.parse("2026-10-01"), LocalDate.parse("2026-10-31"), LocalDate.parse("2026-10-31")))
                .thenReturn(Map.of());

        servicioA("2026-11-01T01:30:00Z").calcular(null, null);

        verify(repository).contarPorEstado(
                LocalDate.parse("2026-10-01"), LocalDate.parse("2026-10-31"), LocalDate.parse("2026-10-31"));
    }

    @Test
    void periodoVacioDevuelveLosSieteEstadosEnCeroYSinDatos() {
        EstadisticaConsultaResponse r = EstadisticaConsultaService.armar(
                new PeriodoEstadistico(LocalDate.parse("2026-03-01"), LocalDate.parse("2026-03-31")), Map.of());

        assertEquals(List.of("AGENDADA", "ATENDIDA", "CANCELADA_SOCIO", "CANCELADA_INSTITUCION",
                "NO_ASISTIO", "NO_ATENDIDA", "NO_SE_PRESENTO"), List.copyOf(r.estados().keySet()));
        r.estados().values().forEach(cantidad -> assertEquals(0L, cantidad));
        assertEquals(0, r.totalConsultas());
        assertNull(r.porcentajeCancelacion());
        assertEquals("Sin datos", r.porcentajeCancelacionTexto());
    }

    private static EstadisticaConsultaResponse armar(Map<String, Long> contados) {
        return EstadisticaConsultaService.armar(
                new PeriodoEstadistico(LocalDate.parse("2026-03-01"), LocalDate.parse("2026-03-31")), contados);
    }

    @Test
    void conConsultasPeroSinCanceladasPorSocioElPorcentajeEsCero() {
        EstadisticaConsultaResponse r = armar(Map.of("AGENDADA", 2L, "CANCELADA_INSTITUCION", 5L));

        assertEquals(7, r.totalConsultas());
        assertEquals(0, r.canceladasPorSocio());
        assertEquals(0, r.porcentajeCancelacion().signum());
        assertEquals("0 %", r.porcentajeCancelacionTexto());
    }

    @Test
    void porcentajeParcialRedondeadoADosDecimalesSinContarLasCanceladasPorLaInstitucion() {
        EstadisticaConsultaResponse r = armar(Map.of(
                "AGENDADA", 1L, "CANCELADA_SOCIO", 1L, "CANCELADA_INSTITUCION", 1L));

        assertEquals(3, r.totalConsultas());
        assertEquals(1, r.canceladasPorSocio());
        assertEquals("33.33", r.porcentajeCancelacion().toPlainString());
        assertEquals("33.33 %", r.porcentajeCancelacionTexto());
    }

    @Test
    void porcentajeCienPorCiento() {
        EstadisticaConsultaResponse r = armar(Map.of("CANCELADA_SOCIO", 4L));

        assertEquals("100 %", r.porcentajeCancelacionTexto());
        assertEquals(4, r.totalConsultas());
    }

    @Test
    void elTotalSumaLosSieteEstados() {
        EstadisticaConsultaResponse r = armar(Map.of(
                "AGENDADA", 1L, "ATENDIDA", 2L, "CANCELADA_SOCIO", 3L, "CANCELADA_INSTITUCION", 4L,
                "NO_ASISTIO", 5L, "NO_ATENDIDA", 6L, "NO_SE_PRESENTO", 7L));

        assertEquals(28, r.totalConsultas());
        assertEquals("10.71 %", r.porcentajeCancelacionTexto());
    }

    @Test
    void fechasInvalidasSeRechazanSinConsultarLaBase() {
        EstadisticaConsultaService servicio = servicioA("2026-10-15T12:00:00Z");

        assertEquals("VALIDACION", assertThrows(ApiException.class,
                () -> servicio.calcular("15/03/2026", null)).getCode());
        assertThrows(ApiException.class, () -> servicio.calcular("2026-03-31", "2026-03-01"));
        assertThrows(ApiException.class, () -> servicio.calcular("2026-02-30", null));
        verifyNoInteractions(repository);
    }
}
