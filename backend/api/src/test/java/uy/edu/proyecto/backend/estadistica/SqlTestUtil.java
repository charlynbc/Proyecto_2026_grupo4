package uy.edu.proyecto.backend.estadistica;

import java.util.regex.Pattern;

/** Ayudas para los tests que miran el texto de un SQL. */
final class SqlTestUtil {

    /**
     * Una palabra clave SQL pegada a otra, como {@code ANDNOT}. Pasa cuando se unen fragmentos con {@code +}
     * y un bloque de texto de Java descarta el espacio al final de una linea.
     */
    private static final Pattern PALABRA_PEGADA = Pattern.compile(
            "(?i)\\b(?:AND|OR|NOT|ON|BY|WHEN|THEN|ELSE|FROM|JOIN|WHERE|SELECT|CASE|END)"
                    + "(?:NOT|EXISTS|SELECT|CASE|AND|OR|WHEN|THEN|ELSE|END|FROM|JOIN|WHERE|IS|IN|AS|ON|BY)\\b");

    private SqlTestUtil() {
    }

    static boolean hayPalabraPegada(String sql) {
        return PALABRA_PEGADA.matcher(sql).find();
    }

    /** El SQL con todo espacio en blanco reducido a uno, para buscar fragmentos sin depender del formato. */
    static String normalizado(String sql) {
        return sql.replaceAll("\\s+", " ").trim();
    }
}
