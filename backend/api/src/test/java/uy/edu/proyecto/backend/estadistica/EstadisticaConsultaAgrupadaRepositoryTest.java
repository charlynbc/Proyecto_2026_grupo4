package uy.edu.proyecto.backend.estadistica;

import java.sql.Date;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** El SQL del desglose de Consultas por estado, una agrupacion por vez (sin base de datos). */
class EstadisticaConsultaAgrupadaRepositoryTest {

    private static final LocalDate DESDE = LocalDate.parse("2026-03-01");
    private static final LocalDate HASTA = LocalDate.parse("2026-03-31");
    private static final LocalDate HOY = LocalDate.parse("2026-10-26");

    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final ArgumentCaptor<String> sql = ArgumentCaptor.forClass(String.class);
    private final ArgumentCaptor<Object[]> parametros = ArgumentCaptor.forClass(Object[].class);
    private final ArgumentCaptor<RowMapper<EstadisticaConsultaResponse.Item>> mapeador = mapeadorCaptor();

    @SuppressWarnings({"unchecked", "rawtypes"})
    private static ArgumentCaptor<RowMapper<EstadisticaConsultaResponse.Item>> mapeadorCaptor() {
        return (ArgumentCaptor) ArgumentCaptor.forClass(RowMapper.class);
    }

    /** Ejecuta la agrupacion y devuelve el SQL ya normalizado, comprobando lo comun a las cuatro. */
    private String sqlDe(AgrupacionConsulta agrupacion) {
        assertTrue(new EstadisticaConsultaRepository(jdbc).contarPorGrupo(DESDE, HASTA, HOY, agrupacion).isEmpty());
        verify(jdbc).query(sql.capture(), mapeador.capture(), parametros.capture());

        String consulta = sql.getValue();
        // Periodo sobre la fecha de la consulta, nunca sobre cuando se agendo.
        assertFalse(consulta.contains("agendada_en"));
        assertTrue(consulta.contains("t.fecha >= ?"));
        assertTrue(consulta.contains("t.fecha <= ?"));
        // El estado efectivo es el fragmento unico y las palabras clave quedan separadas.
        assertTrue(consulta.contains(EstadoEfectivoSql.CASE_ESTADO_EFECTIVO));
        assertFalse(SqlTestUtil.hayPalabraPegada(consulta));
        // Nada de datos de pacientes.
        assertFalse(consulta.contains("correo"));
        assertFalse(consulta.contains("afeccion"));
        assertFalse(consulta.contains("c.id_socio AS"));
        // Siete conteos por estado y el total.
        for (String estado : EstadisticaConsultaService.ESTADOS) {
            assertTrue(consulta.contains("COUNT(*) FILTER (WHERE estado = '" + estado + "')"), estado);
        }
        assertTrue(consulta.contains("COUNT(*) AS total"));
        // Tres parametros: hoy, desde, hasta.
        assertEquals(3, consulta.chars().filter(c -> c == '?').count());
        assertArrayEquals(
                new Object[] {Date.valueOf(HOY), Date.valueOf(DESDE), Date.valueOf(HASTA)},
                parametros.getValue());
        return SqlTestUtil.normalizado(consulta);
    }

    @Test
    void especialidadAgrupaPorIdDeEspecialidadYOrdenaPorTotal() {
        String consulta = sqlDe(AgrupacionConsulta.ESPECIALIDAD);

        assertTrue(consulta.contains("ts.id_especialidad AS id"));
        assertTrue(consulta.contains("e.nombre AS nombre"));
        assertTrue(consulta.contains("NULL::text AS apellido"));
        assertTrue(consulta.contains("NULL::text AS ubicacion"));
        assertTrue(consulta.contains("NULL::date AS fecha"));
        assertTrue(consulta.contains("JOIN public.turno_semanal ts ON ts.id_turno_semanal = t.id_turno_semanal"));
        assertTrue(consulta.contains("JOIN public.especialidad e ON e.id_especialidad = ts.id_especialidad"));
        assertFalse(consulta.contains("public.persona"));
        assertFalse(consulta.contains("public.consultorio"));
        assertTrue(consulta.contains("GROUP BY id, nombre, apellido, ubicacion, fecha"));
        assertTrue(consulta.endsWith("ORDER BY total DESC, nombre ASC, apellido ASC NULLS LAST, id ASC"));
    }

    @Test
    void medicoAgrupaPorIdDeCuentaConNombreYApellidoDeLaPersona() {
        String consulta = sqlDe(AgrupacionConsulta.MEDICO);

        assertTrue(consulta.contains("ts.id_medico AS id"));
        assertTrue(consulta.contains("p.nombre AS nombre"));
        assertTrue(consulta.contains("p.apellido AS apellido"));
        assertTrue(consulta.contains("NULL::text AS ubicacion"));
        assertTrue(consulta.contains("NULL::date AS fecha"));
        assertTrue(consulta.contains("JOIN public.turno_semanal ts ON ts.id_turno_semanal = t.id_turno_semanal"));
        assertTrue(consulta.contains("JOIN public.cuenta m ON m.id_cuenta = ts.id_medico "
                + "JOIN public.persona p ON p.ci = m.ci"));
        assertFalse(consulta.contains("public.especialidad"));
        assertFalse(consulta.contains("public.consultorio"));
        // Solo nombre y apellido del medico: ni CI ni correo ni datos de socios.
        assertFalse(consulta.contains("p.ci AS"));
        assertFalse(consulta.contains("m.ci AS"));
        assertFalse(consulta.contains("p.correo"));
        assertTrue(consulta.contains("GROUP BY id, nombre, apellido, ubicacion, fecha"));
        assertTrue(consulta.endsWith("ORDER BY total DESC, nombre ASC, apellido ASC NULLS LAST, id ASC"));
    }

    @Test
    void unItemDeMedicoLlevaElApellidoYNingunOtroCampoOpcional() throws SQLException {
        sqlDe(AgrupacionConsulta.MEDICO);
        ResultSet rs = mock(ResultSet.class);
        when(rs.getLong("id")).thenReturn(9L);
        when(rs.getString("nombre")).thenReturn("Mario");
        when(rs.getString("apellido")).thenReturn("Medina");

        EstadisticaConsultaResponse.Item item = mapeador.getValue().mapRow(rs, 0);

        assertEquals(9L, item.id());
        assertEquals("Mario", item.nombre());
        assertEquals("Medina", item.apellido());
        assertNull(item.ubicacion());
        assertNull(item.fecha());
    }

    @Test
    void consultorioAgrupaPorElConsultorioDelTurnoConNombreYUbicacion() {
        String consulta = sqlDe(AgrupacionConsulta.CONSULTORIO);

        // El consultorio donde se atiende esa fecha (turno), no el del patron semanal.
        assertTrue(consulta.contains("t.id_consultorio AS id"));
        assertFalse(consulta.contains("ts.id_consultorio"));
        assertTrue(consulta.contains("co.nombre AS nombre"));
        assertTrue(consulta.contains("NULL::text AS apellido"));
        assertTrue(consulta.contains("co.ubicacion AS ubicacion"));
        assertTrue(consulta.contains("NULL::date AS fecha"));
        assertTrue(consulta.contains("JOIN public.consultorio co ON co.id_consultorio = t.id_consultorio"));
        assertFalse(consulta.contains("public.especialidad"));
        assertFalse(consulta.contains("public.persona"));
        assertTrue(consulta.contains("GROUP BY id, nombre, apellido, ubicacion, fecha"));
        assertTrue(consulta.endsWith("ORDER BY total DESC, nombre ASC, apellido ASC NULLS LAST, id ASC"));
    }

    @Test
    void unItemDeConsultorioLlevaLaUbicacionYNingunOtroCampoOpcional() throws SQLException {
        sqlDe(AgrupacionConsulta.CONSULTORIO);
        ResultSet rs = mock(ResultSet.class);
        when(rs.getLong("id")).thenReturn(4L);
        when(rs.getString("nombre")).thenReturn("Consultorio 2");
        when(rs.getString("ubicacion")).thenReturn("Planta baja");

        EstadisticaConsultaResponse.Item item = mapeador.getValue().mapRow(rs, 0);

        assertEquals(4L, item.id());
        assertEquals("Consultorio 2", item.nombre());
        assertEquals("Planta baja", item.ubicacion());
        assertNull(item.apellido());
        assertNull(item.fecha());
    }

    @Test
    void fechaAgrupaPorElDiaDeLaConsultaYOrdenaDeMenorAMayor() {
        String consulta = sqlDe(AgrupacionConsulta.FECHA);

        assertTrue(consulta.contains("NULL::bigint AS id"));
        assertTrue(consulta.contains("NULL::text AS nombre"));
        assertTrue(consulta.contains("NULL::text AS apellido"));
        assertTrue(consulta.contains("NULL::text AS ubicacion"));
        assertTrue(consulta.contains("t.fecha AS fecha"));
        // Sin joins de nombres: el dia sale del turno.
        assertFalse(consulta.contains("public.especialidad"));
        assertFalse(consulta.contains("public.persona"));
        assertFalse(consulta.contains("public.consultorio"));
        assertFalse(consulta.contains("public.cuenta"));
        assertTrue(consulta.contains("GROUP BY id, nombre, apellido, ubicacion, fecha"));
        assertTrue(consulta.endsWith("ORDER BY fecha ASC"));
        assertFalse(consulta.contains("total DESC"));
    }

    @Test
    void unItemDeFechaLlevaLaFechaYElIdYElNombreEnNull() throws SQLException {
        sqlDe(AgrupacionConsulta.FECHA);
        ResultSet rs = mock(ResultSet.class);
        when(rs.getLong("id")).thenReturn(0L);
        when(rs.wasNull()).thenReturn(true);
        when(rs.getDate("fecha")).thenReturn(Date.valueOf("2026-03-05"));
        when(rs.getLong("total")).thenReturn(2L);

        EstadisticaConsultaResponse.Item item = mapeador.getValue().mapRow(rs, 0);

        assertNull(item.id());
        assertNull(item.nombre());
        assertNull(item.apellido());
        assertNull(item.ubicacion());
        assertEquals(LocalDate.parse("2026-03-05"), item.fecha());
        assertEquals(2L, item.total());
    }

    @Test
    void cadaFilaSeConvierteEnUnItemConLosSieteEstadosEnOrden() throws SQLException {
        sqlDe(AgrupacionConsulta.ESPECIALIDAD);
        ResultSet rs = mock(ResultSet.class);
        when(rs.getLong("id")).thenReturn(3L);
        when(rs.getString("nombre")).thenReturn("Cardiologia");
        when(rs.getLong("agendada")).thenReturn(1L);
        when(rs.getLong("atendida")).thenReturn(2L);
        when(rs.getLong("cancelada_socio")).thenReturn(3L);
        when(rs.getLong("cancelada_institucion")).thenReturn(4L);
        when(rs.getLong("no_asistio")).thenReturn(5L);
        when(rs.getLong("no_atendida")).thenReturn(6L);
        when(rs.getLong("no_se_presento")).thenReturn(7L);
        when(rs.getLong("total")).thenReturn(28L);

        EstadisticaConsultaResponse.Item item = mapeador.getValue().mapRow(rs, 0);

        assertEquals(3L, item.id());
        assertEquals("Cardiologia", item.nombre());
        assertNull(item.apellido());
        assertNull(item.ubicacion());
        assertNull(item.fecha());
        assertEquals(List.of("AGENDADA", "ATENDIDA", "CANCELADA_SOCIO", "CANCELADA_INSTITUCION",
                "NO_ASISTIO", "NO_ATENDIDA", "NO_SE_PRESENTO"), List.copyOf(item.estados().keySet()));
        assertEquals(List.of(1L, 2L, 3L, 4L, 5L, 6L, 7L), List.copyOf(item.estados().values()));
        assertEquals(28L, item.total());
    }

    @Test
    void elSqlSeArmaConFormattedYNoDejaMarcadoresSinReemplazar() {
        String consulta = sqlDe(AgrupacionConsulta.ESPECIALIDAD);

        assertFalse(consulta.contains("%s"));
        assertFalse(consulta.contains("{"));
        verify(jdbc).query(anyString(), any(RowMapper.class), any(Object[].class));
    }
}
