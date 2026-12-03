package uy.edu.proyecto.backend.anuncio;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.postgresql.util.PSQLException;
import org.postgresql.util.ServerErrorMessage;
import org.springframework.jdbc.BadSqlGrammarException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Cuando falla la consulta, el programa dice el SQLState y la primera linea del servidor, y nada mas. */
class RellenarMiniaturasErrorSqlTest {
    private static final String CLAVE = "clave-storage-de-prueba";
    private static final String REFERENCIA = "novedades/referencia-secreta.png";

    private final ByteArrayOutputStream buffer = new ByteArrayOutputStream();
    private final PrintStream salida = new PrintStream(buffer, true, StandardCharsets.UTF_8);

    private static Map<String, String> entorno() {
        var entorno = new HashMap<String, String>();
        entorno.put("DB_URL", "jdbc:postgresql://db.secreta.example:5432/x");
        entorno.put("DB_USER", "usuario-de-prueba");
        entorno.put("DB_PASSWORD", "clave-db-de-prueba");
        entorno.put("SUPABASE_URL", "https://proyecto.example");
        entorno.put("SUPABASE_SECRET_KEY", CLAVE);
        return entorno;
    }

    /** Un error del servidor tal como lo arma el driver: campos S, V, C, M, D y P separados por NUL. */
    private static PSQLException errorDelServidor(String estado, String mensaje, String detalle) {
        return new PSQLException(new ServerErrorMessage(
                "SERROR\0VERROR\0C" + estado + "\0M" + mensaje + "\0D" + detalle + "\0P120\0\0"));
    }

    private int correrConError(RuntimeException error) {
        return RellenarMiniaturas.ejecutar(new String[0], entorno(), e -> {
            throw error;
        }, salida);
    }

    private String texto() {
        return buffer.toString(StandardCharsets.UTF_8);
    }

    @Test
    void conUnErrorDeGramaticaMuestraSqlStateYElMensajeCorto() {
        var causa = errorDelServidor("42601", "syntax error at or near \"EXISTS\"",
                "Key (referencia)=(" + REFERENCIA + ") " + CLAVE);
        var error = new BadSqlGrammarException("consulta", "SELECT ... " + REFERENCIA + " " + CLAVE,
                new SQLException(causa.getMessage() + " " + CLAVE, "42601", causa));

        int codigo = correrConError(error);

        assertEquals(1, codigo);
        String salidaTexto = texto();
        assertTrue(salidaTexto.contains("BadSqlGrammarException"), salidaTexto);
        assertTrue(salidaTexto.contains("SQLState: 42601"), salidaTexto);
        assertTrue(salidaTexto.contains("syntax error at or near \"EXISTS\""), salidaTexto);
        assertFalse(salidaTexto.contains(CLAVE), salidaTexto);
        assertFalse(salidaTexto.contains(REFERENCIA), salidaTexto);
        assertFalse(salidaTexto.contains("db.secreta"), salidaTexto);
        assertFalse(salidaTexto.contains("Position"), salidaTexto);
        assertFalse(salidaTexto.contains("SELECT"), salidaTexto);
    }

    @Test
    void soloLaPrimeraLineaDelMensajeCortadaA200Caracteres() {
        String largo = "x".repeat(300);
        var causa = errorDelServidor("22P02", largo + "\nsegunda linea " + REFERENCIA, "otro");

        correrConError(new IllegalStateException("envoltorio", causa));

        String linea = texto().lines().filter(l -> l.startsWith("Mensaje del servidor: ")).findFirst().orElseThrow();
        assertEquals("Mensaje del servidor: " + "x".repeat(200), linea);
        assertTrue(texto().contains("SQLState: 22P02"));
        assertFalse(texto().contains("segunda linea"));
        assertFalse(texto().contains(REFERENCIA));
    }

    @Test
    void unMensajeCortoDeVariasLineasMuestraSoloLaPrimera() {
        var causa = errorDelServidor("23505", "primera linea\nsegunda linea " + REFERENCIA, "otro");

        correrConError(new IllegalStateException("envoltorio", causa));

        assertTrue(texto().contains("Mensaje del servidor: primera linea"), texto());
        assertFalse(texto().contains("segunda linea"), texto());
        assertFalse(texto().contains(REFERENCIA), texto());
    }

    @Test
    void unaExcepcionSqlSinMensajeDelServidorMuestraSoloElSqlState() {
        var causa = new SQLException("Connection to db.secreta.example refused " + CLAVE, "08001");

        correrConError(new IllegalStateException("x", causa));

        assertTrue(texto().contains("SQLState: 08001"), texto());
        assertFalse(texto().contains("Mensaje del servidor"), texto());
        assertFalse(texto().contains("db.secreta"), texto());
        assertFalse(texto().contains(CLAVE), texto());
    }

    @Test
    void unSqlStateRaroNoSeImprime() {
        var causa = new SQLException("x", "con " + CLAVE);

        correrConError(new IllegalStateException("x", causa));

        assertFalse(texto().contains("SQLState"), texto());
        assertFalse(texto().contains(CLAVE), texto());
    }

    @Test
    void unErrorSinSqlSigueMostrandoSoloLaClase() {
        int codigo = correrConError(new IllegalStateException("jdbc:postgresql://secreto"));

        assertEquals(1, codigo);
        assertTrue(texto().contains("IllegalStateException"));
        assertFalse(texto().contains("SQLState"));
        assertFalse(texto().contains("secreto"));
    }
}
