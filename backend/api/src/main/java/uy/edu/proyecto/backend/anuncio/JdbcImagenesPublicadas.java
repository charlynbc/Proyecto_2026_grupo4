package uy.edu.proyecto.backend.anuncio;

import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * Solo ejecuta SELECT. Los fragmentos se unen con {@code formatted} y no con {@code +}: un bloque de texto descarta
 * los espacios al final de cada linea y pegaria {@code AND} con {@code NOT EXISTS}.
 */
public class JdbcImagenesPublicadas implements ImagenesPublicadas {
    private static final String NO_ESPERA_BORRADO = """
            NOT EXISTS (SELECT 1 FROM public.anuncio_archivo_pendiente_borrado p
                        WHERE p.referencia_archivo = i.referencia_archivo)
            """;

    private final JdbcTemplate jdbc;

    public JdbcImagenesPublicadas(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public List<FilaImagen> pendientes(long desdeId) {
        return jdbc.query("""
                SELECT i.id_imagen, i.id_anuncio, i.referencia_archivo
                FROM public.imagen_anuncio i
                WHERE i.referencia_archivo IS NOT NULL AND btrim(i.referencia_archivo) <> ''
                  AND i.id_imagen >= ?
                  AND %s
                ORDER BY i.id_anuncio, i.orden, i.id_imagen
                """.formatted(NO_ESPERA_BORRADO),
                (rs, fila) -> new FilaImagen(rs.getLong("id_imagen"), rs.getLong("id_anuncio"),
                        rs.getString("referencia_archivo")), desdeId);
    }

    @Override
    public boolean sigueExistiendo(long idImagen) {
        Integer cantidad = jdbc.queryForObject("""
                SELECT count(*) FROM public.imagen_anuncio i
                WHERE i.id_imagen = ? AND %s
                """.formatted(NO_ESPERA_BORRADO), Integer.class, idImagen);
        return cantidad != null && cantidad > 0;
    }
}
