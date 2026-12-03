package uy.edu.proyecto.backend.anuncio;

import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.Test;
import uy.edu.proyecto.backend.anuncio.RellenadorMiniaturas.Modo;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class InformeMiniaturasTest {
    private static InformeMiniaturas informe(Modo modo, int fallosAlSubir, int infra, List<InformeMiniaturas.Incidencia> incidencias) {
        return new InformeMiniaturas(modo, 10, 4, 3, 1, 2, fallosAlSubir, infra, Duration.ofMillis(1500), incidencias);
    }

    @Test
    void elTextoEnModoPruebaDiceSeCrearian() {
        String texto = informe(Modo.PRUEBA, 0, 0, List.of()).texto();

        assertEquals("Modo: PRUEBA | Revisadas: 10 | Ya tenian miniatura: 4 | Se crearian: 3 | "
                + "Original no encontrado: 1 | No decodificables: 2 | Fallos al subir: 0 | Duracion: 1500 ms\n", texto);
    }

    @Test
    void elTextoEnModoRealDiceCreadasYListaLasIncidencias() {
        var incidencias = List.of(
                new InformeMiniaturas.Incidencia(7, 3, "a.png", "original no encontrado"),
                new InformeMiniaturas.Incidencia(9, 4, "b.jpg", "no se pudo decodificar el original"));

        String texto = informe(Modo.REAL, 1, 0, incidencias).texto();

        assertEquals("Modo: REAL | Revisadas: 10 | Ya tenian miniatura: 4 | Creadas: 3 | "
                + "Original no encontrado: 1 | No decodificables: 2 | Fallos al subir: 1 | Duracion: 1500 ms\n"
                + "7 | 3 | a.png | original no encontrado\n"
                + "9 | 4 | b.jpg | no se pudo decodificar el original\n", texto);
    }

    @Test
    void hayErroresConFallosAlSubirOConErroresDeInfraestructuraPeroNoPorOriginalesMalos() {
        assertFalse(informe(Modo.REAL, 0, 0, List.of()).hayErrores());
        assertTrue(informe(Modo.REAL, 1, 0, List.of()).hayErrores());
        assertTrue(informe(Modo.REAL, 0, 1, List.of()).hayErrores());
    }
}
