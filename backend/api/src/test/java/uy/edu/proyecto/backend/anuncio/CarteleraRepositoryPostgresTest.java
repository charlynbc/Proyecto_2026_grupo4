package uy.edu.proyecto.backend.anuncio;

import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.support.TransactionTemplate;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;

/**
 * La consulta de la lista de gestion con la portada, contra PostgreSQL real. Corre solo con DB_URL (CI, con el
 * esquema cargado). Inserta sus filas dentro de una transaccion y la deshace al terminar: no deja nada.
 */
@EnabledIfEnvironmentVariable(named = "DB_URL", matches = "jdbc:postgresql:.*")
class CarteleraRepositoryPostgresTest {
    private final DriverManagerDataSource datos = new DriverManagerDataSource(System.getenv("DB_URL"),
            System.getenv("DB_USER"), System.getenv("DB_PASSWORD"));
    private final JdbcTemplate jdbc = new JdbcTemplate(datos);
    private final CarteleraRepository repo = new CarteleraRepository(jdbc);

    private void enTransaccion(Runnable prueba) {
        new TransactionTemplate(new DataSourceTransactionManager(datos)).executeWithoutResult(estado -> {
            try {
                prueba.run();
            } finally {
                estado.setRollbackOnly();
            }
        });
    }

    private long anuncio(long idCuenta, String titulo, String publicado) {
        return jdbc.queryForObject("INSERT INTO public.anuncio (id_administrador, titulo, publicado_en) "
                + "VALUES (?, ?, ?::timestamptz) RETURNING id_anuncio", Long.class, idCuenta, titulo, publicado);
    }

    private long imagen(long idAnuncio, String referencia, int orden) {
        return jdbc.queryForObject("INSERT INTO public.imagen_anuncio (id_anuncio, referencia_archivo, orden) "
                + "VALUES (?, ?, ?) RETURNING id_imagen", Long.class, idAnuncio, referencia, orden);
    }

    private long cuentaAdministrador() {
        jdbc.update("INSERT INTO public.persona VALUES ('12345672', 'Ana', 'Admin', DATE '1985-05-05')");
        return jdbc.queryForObject("INSERT INTO public.cuenta (ci, rol, correo, telefono_1) "
                + "VALUES ('12345672', 'ADMINISTRADOR', 'admin@prueba.test', '099111222') RETURNING id_cuenta",
                Long.class);
    }

    @Test
    void laPortadaEsLaPrimeraImagenPorOrdenYDesempataPorIdImagen() {
        enTransaccion(() -> {
            // Sin indices el plan recorre la tabla en orden fisico: solo el ORDER BY da la primera imagen.
            jdbc.execute("SET LOCAL enable_indexscan = off");
            jdbc.execute("SET LOCAL enable_bitmapscan = off");
            jdbc.execute("SET LOCAL enable_indexonlyscan = off");
            long admin = cuentaAdministrador();
            long conImagenes = anuncio(admin, "Con imagenes", "2026-11-02T10:00:00-03:00");
            imagen(conImagenes, "ref/tercera.png", 1);
            long primera = imagen(conImagenes, "ref/primera.png", 0);
            imagen(conImagenes, "ref/empatada.png", 0);

            List<CarteleraRepository.Fila> filas = repo.listar();

            assertEquals(1, filas.size());
            assertEquals(conImagenes, filas.get(0).fila().id());
            assertNotNull(filas.get(0).portada());
            assertEquals(primera, filas.get(0).portada().id());
            assertEquals("ref/primera.png", filas.get(0).portada().referencia());
        });
    }

    @Test
    void unaNovedadSinImagenesTraePortadaNulaYLaListaConservaElOrden() {
        enTransaccion(() -> {
            long admin = cuentaAdministrador();
            long vieja = anuncio(admin, "Vieja sin imagenes", "2026-11-01T10:00:00-03:00");
            long nueva = anuncio(admin, "Nueva con imagen", "2026-11-03T10:00:00-03:00");
            long idImagen = imagen(nueva, "ref/nueva.png", 0);

            List<CarteleraRepository.Fila> filas = repo.listar();

            assertEquals(List.of(nueva, vieja), filas.stream().map(f -> f.fila().id()).toList());
            assertEquals(idImagen, filas.get(0).portada().id());
            assertNull(filas.get(1).portada());
            assertEquals("Vieja sin imagenes", filas.get(1).fila().titulo());
            assertEquals("VIGENTE", filas.get(1).fila().estado());
        });
    }

    @Test
    void administracionPorIdSigueFuncionandoYNoTraePortada() {
        enTransaccion(() -> {
            long admin = cuentaAdministrador();
            long id = anuncio(admin, "Una", "2026-11-02T10:00:00-03:00");
            imagen(id, "ref/una.png", 0);

            AnuncioDTO.Administracion fila = repo.administracion(id);

            assertEquals(id, fila.id());
            assertEquals("Una", fila.titulo());
            assertEquals("VIGENTE", fila.estado());
            assertNull(fila.imagenPortada());
            assertNull(repo.administracion(id + 1000));
        });
    }
}
