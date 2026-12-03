package uy.edu.proyecto.backend.anuncio;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertFalse;

/**
 * Las consultas de solo lectura contra PostgreSQL real: comprueban que la base las acepta (gramatica y tipos).
 * Corren solo con DB_URL (CI, con el esquema cargado); en local sin DB_URL se omiten. No escriben nada.
 */
@EnabledIfEnvironmentVariable(named = "DB_URL", matches = "jdbc:postgresql:.*")
class JdbcImagenesPublicadasPostgresTest {
    private final JdbcImagenesPublicadas repo = new JdbcImagenesPublicadas(new JdbcTemplate(
            new DriverManagerDataSource(System.getenv("DB_URL"), System.getenv("DB_USER"),
                    System.getenv("DB_PASSWORD"))));

    @Test
    void pendientesLaAceptaPostgres() {
        assertDoesNotThrow(() -> repo.pendientes(0L));
    }

    @Test
    void sigueExistiendoLaAceptaPostgres() {
        assertFalse(assertDoesNotThrow(() -> repo.sigueExistiendo(-1L)));
    }
}
