package uy.edu.proyecto.backend.estadistica;

import java.time.LocalDate;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;

/**
 * Las cuatro agrupaciones de Consultas por estado contra PostgreSQL real, solo con SELECT: comprueban que la base
 * acepta el SQL (gramatica, tipos, GROUP BY y ORDER BY) y que el total de cada grupo es la suma de sus siete estados.
 * No necesitan datos especificos. Corren solo con DB_URL (CI, con el esquema cargado); sin DB_URL se omiten.
 */
@EnabledIfEnvironmentVariable(named = "DB_URL", matches = "jdbc:postgresql:.*")
class EstadisticaConsultaAgrupadaPostgresTest {

    private static final LocalDate DESDE = LocalDate.parse("2020-01-01");
    private static final LocalDate HASTA = LocalDate.parse("2030-12-31");

    private final EstadisticaConsultaRepository repo = new EstadisticaConsultaRepository(new JdbcTemplate(
            new DriverManagerDataSource(System.getenv("DB_URL"), System.getenv("DB_USER"),
                    System.getenv("DB_PASSWORD"))));

    @Test
    void lasCuatroAgrupacionesLasAceptaPostgresYCadaTotalEsLaSumaDeSusEstados() {
        for (AgrupacionConsulta agrupacion : AgrupacionConsulta.values()) {
            List<EstadisticaConsultaResponse.Item> items = assertDoesNotThrow(
                    () -> repo.contarPorGrupo(DESDE, HASTA, LocalDate.now(), agrupacion), agrupacion.name());

            assertNotNull(items, agrupacion.name());
            for (EstadisticaConsultaResponse.Item item : items) {
                assertEquals(EstadisticaConsultaService.ESTADOS, List.copyOf(item.estados().keySet()),
                        agrupacion.name());
                long suma = item.estados().values().stream().mapToLong(Long::longValue).sum();
                assertEquals(suma, item.total(), agrupacion + " " + item);
            }
        }
    }

    @Test
    void laConsultaPorEstadoSinAgruparLaAceptaPostgres() {
        assertDoesNotThrow(() -> repo.contarPorEstado(DESDE, HASTA, LocalDate.now()));
    }
}
