package uy.edu.proyecto.backend.estadistica;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** El fragmento SQL unico del estado efectivo de una consulta (RF-41). */
class EstadoEfectivoSqlTest {

    private final String sql = SqlTestUtil.normalizado(EstadoEfectivoSql.CASE_ESTADO_EFECTIVO);

    @Test
    void derivaNoAtendidaYNoAsistioDeUnaAgendadaSinResultadoDeUnDiaTerminado() {
        assertTrue(sql.startsWith("CASE WHEN c.estado = 'AGENDADA' AND c.fecha_resultado IS NULL AND t.fecha < ? THEN"));
        assertTrue(sql.contains("THEN 'NO_ATENDIDA' ELSE 'NO_ASISTIO' END"));
        assertTrue(sql.endsWith("ELSE c.estado END"));
    }

    @Test
    void elAvisoDeLlegadaSeConsultaConExistsPorSocioYDia() {
        assertTrue(sql.contains("WHEN EXISTS ( SELECT 1 FROM public.aviso_llegada a "
                + "WHERE a.id_socio = c.id_socio AND a.fecha = t.fecha )"));
        assertFalse(sql.contains("JOIN"));
    }

    @Test
    void usaLosAliasCYTYUnSoloParametroParaHoy() {
        assertEquals(1, sql.chars().filter(c -> c == '?').count());
        assertFalse(sql.contains("agendada_en"));
        assertFalse(sql.contains("persona"));
    }

    @Test
    void noTerminaEnEspacioParaPoderUnirseConFormatted() {
        assertEquals(EstadoEfectivoSql.CASE_ESTADO_EFECTIVO.stripTrailing(), EstadoEfectivoSql.CASE_ESTADO_EFECTIVO);
        assertFalse(SqlTestUtil.hayPalabraPegada(sql));
    }
}
