package uy.edu.proyecto.backend.anuncio;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.SQLException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Map;
import java.util.Properties;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import uy.edu.proyecto.backend.anuncio.RellenadorMiniaturas.Modo;

/**
 * Rellena las miniaturas de las novedades publicadas antes de que se generaran. Sin Spring: lee su configuracion
 * del entorno. Por defecto es un ensayo (modo de prueba) que no escribe nada; con {@code --aplicar} agrega los
 * objetos {@code mini/} que faltan. Nunca modifica ni borra originales ni la base.
 *
 * <p>Argumentos: {@code --aplicar}, {@code --limite N}, {@code --desde-id N}, {@code --informe ruta}. Variables:
 * {@code DB_URL}, {@code DB_USER}, {@code DB_PASSWORD}, {@code SUPABASE_URL}, {@code SUPABASE_SECRET_KEY} (o
 * {@code SUPABASE_SERVICE_ROLE_KEY}) y, opcional, {@code ANUNCIOS_BUCKET} (por defecto {@code anuncios}).</p>
 *
 * <p>Codigo de salida: 0 sin errores de infraestructura ni fallos al subir; 1 si los hubo; 2 si los argumentos o
 * el entorno son invalidos.</p>
 */
public final class RellenarMiniaturas {
    static final int SALIDA_OK = 0;
    static final int SALIDA_ERRORES = 1;
    static final int SALIDA_USO = 2;
    private static final Duration PAUSA_REINTENTO = Duration.ofSeconds(1);

    /** Lo que necesita la corrida; los tests lo reemplazan. */
    public record Dependencias(AlmacenImagenes almacen, ImagenesPublicadas imagenes) { }

    @FunctionalInterface
    public interface FabricaDependencias {
        Dependencias crear(Map<String, String> entorno);
    }

    private RellenarMiniaturas() { }

    public static void main(String[] args) {
        System.exit(ejecutar(args, System.getenv(), fabricaReal(), System.out));
    }

    /** Conexion de solo lectura a la base y el Storage configurados. No se conecta hasta que se usa. */
    static FabricaDependencias fabricaReal() {
        return entorno -> {
            var datos = new DriverManagerDataSource(entorno.get("DB_URL"), entorno.get("DB_USER"),
                    entorno.get("DB_PASSWORD")) {
                @Override
                protected Connection getConnectionFromDriver(Properties propiedades) throws SQLException {
                    Connection conexion = super.getConnectionFromDriver(propiedades);
                    conexion.setReadOnly(true);
                    return conexion;
                }
            };
            return new Dependencias(
                    new SupabaseAlmacenImagenes(entorno.get("SUPABASE_URL"), clave(entorno), bucket(entorno)),
                    new JdbcImagenesPublicadas(new JdbcTemplate(datos)));
        };
    }

    static String bucket(Map<String, String> entorno) {
        String bucket = entorno.get("ANUNCIOS_BUCKET");
        return bucket == null || bucket.isBlank() ? "anuncios" : bucket;
    }

    private static String clave(Map<String, String> entorno) {
        String clave = entorno.get("SUPABASE_SECRET_KEY");
        return clave == null || clave.isBlank() ? entorno.get("SUPABASE_SERVICE_ROLE_KEY") : clave;
    }

    private static boolean falta(String valor) {
        return valor == null || valor.isBlank();
    }

    /** Todo el programa, con el entorno, la fabrica y la salida a eleccion. Devuelve el codigo de salida. */
    static int ejecutar(String[] args, Map<String, String> entorno, FabricaDependencias fabrica, PrintStream salida) {
        Modo modo = Modo.PRUEBA;
        Integer limite = null;
        long desdeId = 0;
        String informe = null;
        for (int i = 0; i < args.length; i++) {
            String argumento = args[i];
            switch (argumento) {
                case "--aplicar" -> modo = Modo.REAL;
                case "--limite" -> {
                    Long valor = numero(args, i + 1, 1);
                    if (valor == null || valor > Integer.MAX_VALUE) {
                        return uso(salida, "El valor de --limite debe ser un numero entero mayor que 0");
                    }
                    limite = valor.intValue();
                    i++;
                }
                case "--desde-id" -> {
                    Long valor = numero(args, i + 1, 0);
                    if (valor == null) {
                        return uso(salida, "El valor de --desde-id debe ser un numero entero mayor o igual que 0");
                    }
                    desdeId = valor;
                    i++;
                }
                case "--informe" -> {
                    if (i + 1 >= args.length) return uso(salida, "Falta el valor de --informe");
                    informe = args[++i];
                }
                default -> {
                    return uso(salida, "Argumento desconocido: " + argumento);
                }
            }
        }

        var faltantes = new ArrayList<String>();
        for (String nombre : new String[] {"DB_URL", "DB_USER", "DB_PASSWORD", "SUPABASE_URL"}) {
            if (falta(entorno.get(nombre))) faltantes.add(nombre);
        }
        if (falta(clave(entorno))) faltantes.add("SUPABASE_SECRET_KEY (o SUPABASE_SERVICE_ROLE_KEY)");
        if (!faltantes.isEmpty()) {
            return uso(salida, "Faltan variables de entorno: " + String.join(", ", faltantes));
        }

        salida.println("Modo: " + modo);
        if (modo == Modo.REAL) salida.println("Se van a escribir miniaturas en el Storage configurado");

        InformeMiniaturas resultado;
        try {
            var dependencias = fabrica.crear(entorno);
            resultado = new RellenadorMiniaturas(dependencias.almacen(), dependencias.imagenes(), modo, limite,
                    desdeId, PAUSA_REINTENTO).ejecutar();
        } catch (RuntimeException error) {
            // Solo la clase y, si es de SQL, el SQLState y la primera linea del servidor: el mensaje completo
            // podria traer la URL de la base o del Storage.
            salida.println("La corrida termino con un error (" + error.getClass().getSimpleName() + ")");
            detalleSql(error, salida);
            return SALIDA_ERRORES;
        }
        salida.print(resultado.texto());
        if (informe != null) {
            try {
                Files.writeString(Path.of(informe), resultado.texto(), StandardCharsets.UTF_8);
            } catch (IOException | RuntimeException error) {
                salida.println("No se pudo escribir el informe (" + error.getClass().getSimpleName() + ")");
                return SALIDA_ERRORES;
            }
        }
        return resultado.hayErrores() ? SALIDA_ERRORES : SALIDA_OK;
    }

    /** Si la causa es una excepcion de SQL, imprime su SQLState y la primera linea del mensaje del servidor. */
    private static void detalleSql(Throwable error, PrintStream salida) {
        String estado = null;
        String mensaje = null;
        Throwable actual = error;
        for (int i = 0; actual != null && i < 10; i++, actual = actual.getCause()) {
            if (!(actual instanceof SQLException sql)) continue;
            if (estado == null && sql.getSQLState() != null && sql.getSQLState().matches("[0-9A-Z]{5}")) {
                estado = sql.getSQLState();
            }
            if (mensaje == null) mensaje = mensajeDelServidor(sql);
        }
        if (estado != null) salida.println("SQLState: " + estado);
        if (mensaje != null) salida.println("Mensaje del servidor: " + mensaje);
    }

    /**
     * La primera linea de {@code getServerErrorMessage().getMessage()} de la excepcion del driver de PostgreSQL,
     * cortada a 200 caracteres; null si no es de ese driver. Por reflexion porque el driver no esta en tiempo de
     * compilacion. Nunca usa el mensaje completo de la excepcion.
     */
    private static String mensajeDelServidor(SQLException error) {
        if (!error.getClass().getName().startsWith("org.postgresql.")) return null;
        try {
            Object servidor = error.getClass().getMethod("getServerErrorMessage").invoke(error);
            if (servidor == null) return null;
            Object mensaje = servidor.getClass().getMethod("getMessage").invoke(servidor);
            if (!(mensaje instanceof String texto)) return null;
            String primera = texto.lines().findFirst().orElse("");
            return primera.length() > 200 ? primera.substring(0, 200) : primera;
        } catch (ReflectiveOperationException | RuntimeException falla) {
            return null;
        }
    }

    /** El entero en {@code args[posicion]}, o null si falta, no es un numero entero o es menor que {@code minimo}. */
    private static Long numero(String[] args, int posicion, long minimo) {
        if (posicion >= args.length) return null;
        try {
            long valor = Long.parseLong(args[posicion]);
            return valor < minimo ? null : valor;
        } catch (NumberFormatException error) {
            return null;
        }
    }

    private static int uso(PrintStream salida, String mensaje) {
        salida.println(mensaje);
        return SALIDA_USO;
    }
}
