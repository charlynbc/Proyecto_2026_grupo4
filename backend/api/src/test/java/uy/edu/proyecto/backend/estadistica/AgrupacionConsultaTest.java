package uy.edu.proyecto.backend.estadistica;

import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

import uy.edu.proyecto.backend.exception.ApiException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;

/** Validacion del parametro agruparPor de Consultas por estado. */
class AgrupacionConsultaTest {

    @Test
    void aceptaLasCuatroAgrupacionesEnMayusculas() {
        assertSame(AgrupacionConsulta.ESPECIALIDAD, AgrupacionConsulta.interpretar("ESPECIALIDAD"));
        assertSame(AgrupacionConsulta.MEDICO, AgrupacionConsulta.interpretar("MEDICO"));
        assertSame(AgrupacionConsulta.CONSULTORIO, AgrupacionConsulta.interpretar("CONSULTORIO"));
        assertSame(AgrupacionConsulta.FECHA, AgrupacionConsulta.interpretar("FECHA"));
    }

    @Test
    void aceptaMinusculasYEspacios() {
        assertSame(AgrupacionConsulta.MEDICO, AgrupacionConsulta.interpretar("medico"));
        assertSame(AgrupacionConsulta.FECHA, AgrupacionConsulta.interpretar("  Fecha "));
        assertSame(AgrupacionConsulta.CONSULTORIO, AgrupacionConsulta.interpretar("\tconsultorio\n"));
    }

    @Test
    void ausenteVacioOEnBlancoEquivaleASinAgrupar() {
        assertNull(AgrupacionConsulta.interpretar(null));
        assertNull(AgrupacionConsulta.interpretar(""));
        assertNull(AgrupacionConsulta.interpretar("   "));
    }

    @Test
    void cualquierOtroValorEsUn400DeValidacionConElMensajeExacto() {
        for (String invalido : new String[] {"otro", "ESPECIALIDADES", "MEDICO,FECHA", "1", "fecha;DROP", "médico"}) {
            ApiException e = assertThrows(ApiException.class, () -> AgrupacionConsulta.interpretar(invalido), invalido);
            assertEquals(HttpStatus.BAD_REQUEST, e.getStatus());
            assertEquals("VALIDACION", e.getCode());
            assertEquals("agruparPor debe ser ESPECIALIDAD, MEDICO, CONSULTORIO o FECHA", e.getMessage());
        }
    }
}
