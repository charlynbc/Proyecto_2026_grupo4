package uy.edu.proyecto.backend.anuncio;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.http.HttpStatus;
import uy.edu.proyecto.backend.exception.ApiException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** El programa de linea de comandos con una fabrica falsa: no abre conexiones ni habla con Storage. */
class RellenarMiniaturasTest {
    private static final String ADVERTENCIA = "Se van a escribir miniaturas en el Storage configurado";

    private final AlmacenImagenes almacen = mock(AlmacenImagenes.class);
    private final ImagenesPublicadas imagenes = mock(ImagenesPublicadas.class);
    private final AtomicInteger fabricaLlamada = new AtomicInteger();
    private final ByteArrayOutputStream buffer = new ByteArrayOutputStream();
    private final PrintStream salida = new PrintStream(buffer, true, StandardCharsets.UTF_8);

    private final RellenarMiniaturas.FabricaDependencias fabrica = entorno -> {
        fabricaLlamada.incrementAndGet();
        return new RellenarMiniaturas.Dependencias(almacen, imagenes);
    };

    private static Map<String, String> entornoCompleto() {
        var entorno = new HashMap<String, String>();
        entorno.put("DB_URL", "jdbc:postgresql://db.example:5432/x");
        entorno.put("DB_USER", "usuario-de-prueba");
        entorno.put("DB_PASSWORD", "clave-db-de-prueba");
        entorno.put("SUPABASE_URL", "https://proyecto.example");
        entorno.put("SUPABASE_SECRET_KEY", "clave-storage-de-prueba");
        return entorno;
    }

    private int correr(Map<String, String> entorno, String... args) {
        return RellenarMiniaturas.ejecutar(args, entorno, fabrica, salida);
    }

    private String texto() {
        return buffer.toString(StandardCharsets.UTF_8);
    }

    private void tresFaltantes() {
        when(imagenes.pendientes(0L)).thenReturn(List.of(new FilaImagen(1, 10, "a.png"),
                new FilaImagen(2, 10, "b.png"), new FilaImagen(3, 10, "c.png")));
        when(almacen.listar("mini")).thenReturn(Set.of());
    }

    // --- modo ---

    @Test
    void sinAplicarEsModoPruebaYNoEscribeNada() {
        tresFaltantes();

        int codigo = correr(entornoCompleto());

        assertEquals(0, codigo);
        assertTrue(texto().contains("Modo: PRUEBA"));
        assertTrue(texto().contains("Se crearian: 3"));
        assertFalse(texto().contains(ADVERTENCIA));
        verify(almacen, never()).guardar(anyString(), any(), anyString());
        verify(almacen, never()).leer(anyString());
    }

    @Test
    void conAplicarEsModoRealYAdvierteQueEscribe() {
        when(imagenes.pendientes(0L)).thenReturn(List.of());
        when(almacen.listar("mini")).thenReturn(Set.of());

        int codigo = correr(entornoCompleto(), "--aplicar");

        assertEquals(0, codigo);
        assertTrue(texto().contains(ADVERTENCIA));
        assertTrue(texto().contains("Modo: REAL"));
        assertTrue(texto().indexOf(ADVERTENCIA) < texto().indexOf("Revisadas"));
    }

    @Test
    void limiteYDesdeIdLleganAlRellenador() {
        when(imagenes.pendientes(77L)).thenReturn(List.of(new FilaImagen(80, 10, "a.png"),
                new FilaImagen(81, 10, "b.png"), new FilaImagen(82, 10, "c.png")));
        when(almacen.listar("mini")).thenReturn(Set.of());

        correr(entornoCompleto(), "--limite", "2", "--desde-id", "77");

        verify(imagenes).pendientes(77L);
        assertTrue(texto().contains("Se crearian: 2"));
    }

    // --- argumentos y entorno ---

    @Test
    void losArgumentosInvalidosDan2YNoTocanLaFabrica() {
        for (var args : List.of(new String[] {"--foo"}, new String[] {"--limite", "abc"},
                new String[] {"--limite"}, new String[] {"--limite", "0"},
                new String[] {"--desde-id", "-1"}, new String[] {"--desde-id", "1.5"},
                new String[] {"--informe"})) {
            assertEquals(2, correr(entornoCompleto(), args), String.join(" ", args));
        }

        assertEquals(0, fabricaLlamada.get());
        assertTrue(texto().contains("Argumento desconocido: --foo"));
        assertTrue(texto().contains("--limite debe ser un numero entero mayor que 0"));
    }

    @Test
    void siFaltanVariablesDa2YLasNombraSinMostrarValores() {
        var entorno = entornoCompleto();
        entorno.remove("DB_URL");
        entorno.remove("SUPABASE_SECRET_KEY");

        int codigo = correr(entorno, "--aplicar");

        assertEquals(2, codigo);
        assertEquals(0, fabricaLlamada.get());
        assertTrue(texto().contains("DB_URL"));
        assertTrue(texto().contains("SUPABASE_SECRET_KEY"));
        assertFalse(texto().contains("clave-db-de-prueba"));
        assertFalse(texto().contains("usuario-de-prueba"));
        assertFalse(texto().contains("https://proyecto.example"));
    }

    @Test
    void laClaveDeRolDeServicioAlternativaTambienSirve() {
        var entorno = entornoCompleto();
        entorno.remove("SUPABASE_SECRET_KEY");
        entorno.put("SUPABASE_SERVICE_ROLE_KEY", "otra-clave-de-prueba");
        when(imagenes.pendientes(0L)).thenReturn(List.of());
        when(almacen.listar("mini")).thenReturn(Set.of());

        assertEquals(0, correr(entorno));
    }

    @Test
    void elBucketPorDefectoEsAnuncios() {
        var entorno = entornoCompleto();
        assertEquals("anuncios", RellenarMiniaturas.bucket(entorno));
        entorno.put("ANUNCIOS_BUCKET", "  ");
        assertEquals("anuncios", RellenarMiniaturas.bucket(entorno));
        entorno.put("ANUNCIOS_BUCKET", "otro");
        assertEquals("otro", RellenarMiniaturas.bucket(entorno));
    }

    // --- codigos de salida ---

    @Test
    void conFallosAlSubirTerminaConCodigo1() {
        when(imagenes.pendientes(0L)).thenReturn(List.of(new FilaImagen(1, 10, "a.png")));
        when(imagenes.sigueExistiendo(1L)).thenReturn(true);
        when(almacen.listar("mini")).thenReturn(Set.of());
        when(almacen.leer("a.png")).thenReturn(ImagenesDePrueba.png(800, 800));
        org.mockito.Mockito.doThrow(new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "X", "http://x"))
                .when(almacen).guardar(anyString(), any(), anyString());

        int codigo = correr(entornoCompleto(), "--aplicar");

        assertEquals(1, codigo);
        assertTrue(texto().contains("Fallos al subir: 1"));
    }

    @Test
    void siFallaElListadoTerminaConCodigo1SinMostrarElMensaje() {
        when(imagenes.pendientes(0L)).thenReturn(List.of());
        when(almacen.listar("mini")).thenThrow(new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "X", "http://x?k=1"));

        int codigo = correr(entornoCompleto());

        assertEquals(1, codigo);
        assertTrue(texto().contains("ApiException"));
        assertFalse(texto().contains("http"));
    }

    @Test
    void siNoSePuedePrepararLaConexionTerminaConCodigo1() {
        int codigo = RellenarMiniaturas.ejecutar(new String[0], entornoCompleto(), entorno -> {
            throw new IllegalStateException("jdbc:postgresql://secreto");
        }, salida);

        assertEquals(1, codigo);
        assertTrue(texto().contains("IllegalStateException"));
        assertFalse(texto().contains("secreto"));
    }

    // --- informe en archivo ---

    @Test
    void conInformeEscribeElArchivoEnUtf8(@TempDir Path directorio) throws Exception {
        tresFaltantes();
        Path archivo = directorio.resolve("informe.txt");

        int codigo = correr(entornoCompleto(), "--informe", archivo.toString());

        assertEquals(0, codigo);
        String contenido = Files.readString(archivo, StandardCharsets.UTF_8);
        assertTrue(contenido.startsWith("Modo: PRUEBA | Revisadas: 3 | Ya tenian miniatura: 0 | Se crearian: 3"));
        assertTrue(texto().contains(contenido.lines().findFirst().orElseThrow().substring(0, 40)));
    }

    @Test
    void laFabricaRealArmaLasDependenciasSinConectarse() {
        var dependencias = RellenarMiniaturas.fabricaReal().crear(entornoCompleto());

        assertNotNull(dependencias.almacen());
        assertNotNull(dependencias.imagenes());
    }
}
