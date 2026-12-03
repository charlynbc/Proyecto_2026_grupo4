package uy.edu.proyecto.backend.estadistica;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SqlTestUtilTest {

    @Test
    void detectaPalabrasClavePegadas() {
        assertTrue(SqlTestUtil.hayPalabraPegada("WHERE x = ? ANDNOT EXISTS (SELECT 1)"));
        assertTrue(SqlTestUtil.hayPalabraPegada("a = 1 ORNOT b"));
        assertTrue(SqlTestUtil.hayPalabraPegada("FROMJOIN t"));
        assertTrue(SqlTestUtil.hayPalabraPegada("andnot exists"));
    }

    @Test
    void noMarcaSqlBienEscritoNiIdentificadoresComunes() {
        assertFalse(SqlTestUtil.hayPalabraPegada(
                "WHERE x = ? AND NOT EXISTS (SELECT 1) ORDER BY total DESC, no_asistio, nombre"));
        assertFalse(SqlTestUtil.hayPalabraPegada("COUNT(*) FILTER (WHERE estado = 'NO_ATENDIDA') AS no_atendida"));
    }

    @Test
    void normalizaElEspacioEnBlanco() {
        assertEquals("SELECT 1 FROM t", SqlTestUtil.normalizado("SELECT   1\n   FROM\tt \n"));
    }
}
