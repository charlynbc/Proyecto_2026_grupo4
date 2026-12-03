package uy.edu.proyecto.backend.auth;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.sql.ResultSet;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

/** La consulta del enlace de primer ingreso, sin base de datos: SQL y mapeo de columnas. */
class PrimerIngresoRepositoryTest {

    private final JdbcTemplate jdbcTemplate = mock(JdbcTemplate.class);
    private final PrimerIngresoRepository repository = new PrimerIngresoRepository(jdbcTemplate);

    private Optional<DatosContactoEnlaceResponse> buscar(
            String telefono1, String telefono2, String direccion
    ) throws Exception {
        ResultSet rs = mock(ResultSet.class);
        when(rs.getString("telefono_1")).thenReturn(telefono1);
        when(rs.getString("telefono_2")).thenReturn(telefono2);
        when(rs.getString("direccion")).thenReturn(direccion);
        when(jdbcTemplate.query(anyString(), any(RowMapper.class), eq("hash-del-token")))
                .thenAnswer(invocation -> {
                    RowMapper<?> mapper = invocation.getArgument(1);
                    return List.of(mapper.mapRow(rs, 0));
                });
        return repository.buscarContactoDeEnlaceVigente("hash-del-token");
    }

    @Test
    void mapeaCadaColumnaASuCampo() throws Exception {
        DatosContactoEnlaceResponse datos = buscar("099111222", "098333444", "Av. Italia 1234")
                .orElseThrow();

        assertEquals("099111222", datos.telefono1());
        assertEquals("098333444", datos.telefono2());
        assertEquals("Av. Italia 1234", datos.direccion());
    }

    @Test
    void conservaLosNulosDeTelefono2YDireccion() throws Exception {
        DatosContactoEnlaceResponse datos = buscar("099111222", null, null).orElseThrow();

        assertEquals("099111222", datos.telefono1());
        assertNull(datos.telefono2());
        assertNull(datos.direccion());
    }

    @Test
    void sinFilaDevuelveVacio() {
        when(jdbcTemplate.query(anyString(), any(RowMapper.class), eq("hash-del-token")))
                .thenReturn(List.of());

        assertTrue(repository.buscarContactoDeEnlaceVigente("hash-del-token").isEmpty());
    }

    @Test
    void laConsultaExigeEnlaceVigenteDePrimerIngresoYCuentaPendiente() throws Exception {
        buscar("099111222", null, null);
        ArgumentCaptor<String> sql = ArgumentCaptor.forClass(String.class);
        verify(jdbcTemplate).query(sql.capture(), any(RowMapper.class), eq("hash-del-token"));

        String texto = sql.getValue().replaceAll("\\s+", " ");
        assertTrue(texto.contains("SELECT c.telefono_1, c.telefono_2, c.direccion FROM"), texto);
        assertTrue(texto.contains("e.token_hash = ?"), texto);
        assertTrue(texto.contains("e.tipo = 'PRIMER_INGRESO'"), texto);
        assertTrue(texto.contains("e.usado_en IS NULL"), texto);
        assertTrue(texto.contains("e.vence_en > CURRENT_TIMESTAMP"), texto);
        assertTrue(texto.contains("c.habilitada = TRUE"), texto);
        assertTrue(texto.contains("c.primer_ingreso_completado = FALSE"), texto);
        assertTrue(!texto.contains("FOR UPDATE"), "No debe bloquear: es solo lectura");
    }
}
