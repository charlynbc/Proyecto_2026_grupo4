package uy.edu.proyecto.backend.anuncio;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** La consulta, con un JdbcTemplate simulado: solo lee y excluye lo que esta en la cola de borrado. */
class JdbcImagenesPublicadasTest {
    private static final java.util.regex.Pattern PALABRA_PEGADA =
            java.util.regex.Pattern.compile("(?i)\\b(AND|OR)(NOT|EXISTS)\\b");

    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final JdbcImagenesPublicadas repo = new JdbcImagenesPublicadas(jdbc);

    @Test
    @SuppressWarnings("unchecked")
    void pendientesFiltraPorIdOrdenaYExcluyeLaColaDeBorrado() throws SQLException {
        repo.pendientes(5L);

        var sql = ArgumentCaptor.forClass(String.class);
        var mapeador = ArgumentCaptor.forClass(RowMapper.class);
        verify(jdbc).query(sql.capture(), mapeador.capture(), eq(5L));
        String consulta = sql.getValue().replaceAll("\\s+", " ");
        assertTrue(consulta.contains("FROM public.imagen_anuncio i"));
        assertTrue(consulta.contains("btrim(i.referencia_archivo) <> ''"));
        assertTrue(consulta.contains("i.id_imagen >= ?"));
        assertTrue(consulta.contains("NOT EXISTS (SELECT 1 FROM public.anuncio_archivo_pendiente_borrado p "
                + "WHERE p.referencia_archivo = i.referencia_archivo)"));
        assertTrue(consulta.contains("ORDER BY i.id_anuncio, i.orden, i.id_imagen"));
        String mayusculas = consulta.toUpperCase();
        assertFalse(mayusculas.contains("INSERT") || mayusculas.contains("UPDATE") || mayusculas.contains("DELETE"));

        var rs = mock(ResultSet.class);
        when(rs.getLong("id_imagen")).thenReturn(7L);
        when(rs.getLong("id_anuncio")).thenReturn(3L);
        when(rs.getString("referencia_archivo")).thenReturn("a.png");
        assertEquals(new FilaImagen(7, 3, "a.png"), mapeador.getValue().mapRow(rs, 0));
    }

    /** Los espacios finales de un bloque de texto se descartan: el SQL no puede pegar AND con NOT EXISTS. */
    @Test
    @SuppressWarnings("unchecked")
    void pendientesNoPegaLasPalabrasAlConcatenarLosFragmentos() {
        repo.pendientes(0L);

        var sql = ArgumentCaptor.forClass(String.class);
        verify(jdbc).query(sql.capture(), org.mockito.ArgumentMatchers.<RowMapper<FilaImagen>>any(), eq(0L));
        String consulta = sql.getValue().replaceAll("\\s+", " ");
        assertTrue(consulta.contains("i.id_imagen >= ? AND NOT EXISTS (SELECT 1"), consulta);
        assertFalse(PALABRA_PEGADA.matcher(consulta).find(), consulta);
    }

    @Test
    void sigueExistiendoNoPegaLasPalabrasAlConcatenarLosFragmentos() {
        repo.sigueExistiendo(3L);

        var sql = ArgumentCaptor.forClass(String.class);
        verify(jdbc).queryForObject(sql.capture(), eq(Integer.class), eq(3L));
        String consulta = sql.getValue().replaceAll("\\s+", " ");
        assertTrue(consulta.contains("WHERE i.id_imagen = ? AND NOT EXISTS (SELECT 1"), consulta);
        assertFalse(PALABRA_PEGADA.matcher(consulta).find(), consulta);
    }

    @Test
    void sigueExistiendoEsVerdaderoConUnaFilaYFalsoSinFilas() {
        when(jdbc.queryForObject(anyString(), eq(Integer.class), eq(9L))).thenReturn(1);
        when(jdbc.queryForObject(anyString(), eq(Integer.class), eq(10L))).thenReturn(0);

        assertTrue(repo.sigueExistiendo(9L));
        assertFalse(repo.sigueExistiendo(10L));
    }

    @Test
    void laListaDePendientesEsLaDelJdbc() {
        var fila = new FilaImagen(1, 2, "a.png");
        when(jdbc.query(anyString(), org.mockito.ArgumentMatchers.<RowMapper<FilaImagen>>any(), eq(0L)))
                .thenReturn(List.of(fila));

        assertEquals(List.of(fila), repo.pendientes(0L));
    }
}
