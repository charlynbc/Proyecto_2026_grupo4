package uy.edu.proyecto.backend.atencion;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.sql.ResultSet;
import java.time.LocalDate;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

import uy.edu.proyecto.backend.atencion.AtencionRepository.ConsultaResultado;

/** La consulta que bloquea la consulta a resolver, sin base: SQL y mapeo de columnas. */
class AtencionRepositoryConsultaTest {

    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final AtencionRepository repository = new AtencionRepository(jdbc);

    private ConsultaResultado bloquear() throws Exception {
        ResultSet rs = mock(ResultSet.class);
        when(rs.getLong("id_consulta")).thenReturn(9001L);
        when(rs.getLong("id_socio")).thenReturn(91L);
        when(rs.getString("estado")).thenReturn("AGENDADA");
        when(rs.getObject("fecha", LocalDate.class)).thenReturn(LocalDate.of(2026, 11, 3));
        when(rs.getString("socio_ci")).thenReturn("34567894");
        when(rs.getString("medico_ci")).thenReturn("23456789");
        when(rs.getString("especialidad_nombre")).thenReturn("Cardiología");
        when(rs.getString("medico_nombre")).thenReturn("Íñigo");
        when(rs.getString("medico_apellido")).thenReturn("Muñoz");
        when(jdbc.query(anyString(), any(RowMapper.class), eq(17L), eq(9001L)))
                .thenAnswer(invocation -> {
                    RowMapper<?> mapper = invocation.getArgument(1);
                    return List.of(mapper.mapRow(rs, 0));
                });
        return repository.bloquearConsulta(17L, 9001L).orElseThrow();
    }

    @Test
    void traeEspecialidadYNombreYApellidoDelMedicoEnLaMismaConsulta() throws Exception {
        ConsultaResultado consulta = bloquear();

        assertEquals("Cardiología", consulta.especialidad());
        assertEquals("Íñigo", consulta.medicoNombre());
        assertEquals("Muñoz", consulta.medicoApellido());
        assertEquals(LocalDate.of(2026, 11, 3), consulta.fecha());
        assertEquals("23456789", consulta.ciMedico());
    }

    @Test
    void laConsultaUneLaEspecialidadDelTurnoYLaPersonaDelMedico() throws Exception {
        bloquear();
        ArgumentCaptor<String> sql = ArgumentCaptor.forClass(String.class);
        verify(jdbc).query(sql.capture(), any(RowMapper.class), eq(17L), eq(9001L));

        String texto = sql.getValue().replaceAll("[ \n\r\t]+", " ");
        assertTrue(texto.contains("JOIN public.especialidad"), texto);
        assertTrue(texto.contains("ts.id_especialidad"), texto);
        assertTrue(texto.contains("medico_persona.nombre"), texto);
        assertTrue(texto.contains("medico_persona.apellido"), texto);
        assertTrue(texto.contains("FOR UPDATE OF consulta"), texto);
    }
}
