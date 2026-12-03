package uy.edu.proyecto.backend.anuncio;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.function.Function;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import uy.edu.proyecto.backend.exception.ApiException;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** El acceso a Storage contra un servidor HTTP local del JDK; nunca contra un Storage real. */
class SupabaseAlmacenImagenesTest {
    private static final String CLAVE = "clave-de-prueba";

    /** Lo que recibio el servidor en un pedido. */
    record Pedido(String metodo, String ruta, String apikey, String autorizacion, String tipo, byte[] cuerpo) {
        String texto() {
            return new String(cuerpo, StandardCharsets.UTF_8);
        }
    }

    private HttpServer servidor;
    private final List<Pedido> pedidos = new CopyOnWriteArrayList<>();

    @AfterEach
    void cerrar() {
        if (servidor != null) servidor.stop(0);
    }

    private record Respuesta(int estado, byte[] cuerpo) {
        static Respuesta de(int estado, String texto) {
            return new Respuesta(estado, texto.getBytes(StandardCharsets.UTF_8));
        }
    }

    /** Levanta el servidor; {@code respuesta} decide qué contestar a cada pedido. */
    private SupabaseAlmacenImagenes almacen(Function<Pedido, Respuesta> respuesta) throws IOException {
        return almacen(respuesta, Duration.ofSeconds(20));
    }

    private SupabaseAlmacenImagenes almacen(Function<Pedido, Respuesta> respuesta, Duration timeout)
            throws IOException {
        servidor = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        servidor.createContext("/", exchange -> atender(exchange, respuesta));
        servidor.start();
        return new SupabaseAlmacenImagenes("http://127.0.0.1:" + servidor.getAddress().getPort() + "/",
                CLAVE, "anuncios", timeout);
    }

    private void atender(HttpExchange exchange, Function<Pedido, Respuesta> respuesta) throws IOException {
        var cabeceras = exchange.getRequestHeaders();
        var pedido = new Pedido(exchange.getRequestMethod(), exchange.getRequestURI().getPath(),
                cabeceras.getFirst("apikey"), cabeceras.getFirst("Authorization"),
                cabeceras.getFirst("Content-Type"), exchange.getRequestBody().readAllBytes());
        pedidos.add(pedido);
        var r = respuesta.apply(pedido);
        if (r.cuerpo().length == 0) {
            exchange.sendResponseHeaders(r.estado(), -1);
        } else {
            exchange.sendResponseHeaders(r.estado(), r.cuerpo().length);
            exchange.getResponseBody().write(r.cuerpo());
        }
        exchange.close();
    }

    // --- leer ---

    @Test
    void leerDevuelveLosBytesExactosConRutaAuthenticatedYCabeceras() throws IOException {
        byte[] original = {(byte) 0xFF, (byte) 0xD8, 0, 1, (byte) 0x80, (byte) 0xFE, 13, 10, 0x7F};
        var almacen = almacen(p -> new Respuesta(200, original));

        byte[] leido = almacen.leer("3f2b.png");

        assertArrayEquals(original, leido);
        assertEquals(1, pedidos.size());
        var pedido = pedidos.getFirst();
        assertEquals("GET", pedido.metodo());
        assertEquals("/storage/v1/object/authenticated/anuncios/3f2b.png", pedido.ruta());
        assertEquals(CLAVE, pedido.apikey());
        assertEquals("Bearer " + CLAVE, pedido.autorizacion());
    }

    @Test
    void leerConRespuesta404LanzaImagenNoEncontrada() throws IOException {
        var almacen = almacen(p -> Respuesta.de(404, "{}"));

        assertThrows(ImagenNoEncontradaException.class, () -> almacen.leer("x.png"));
    }

    @Test
    void leerConRespuesta400DeStatusCode404LanzaImagenNoEncontrada() throws IOException {
        var almacen = almacen(p -> Respuesta.de(400,
                "{\"statusCode\":\"404\",\"error\":\"not_found\",\"message\":\"Object not found\"}"));

        assertThrows(ImagenNoEncontradaException.class, () -> almacen.leer("x.png"));
    }

    @Test
    void leerConStatusCode404NumericoEnUn400TambienEsNoEncontrada() throws IOException {
        var almacen = almacen(p -> Respuesta.de(400, "{\"statusCode\":404,\"error\":\"not_found\"}"));

        assertThrows(ImagenNoEncontradaException.class, () -> almacen.leer("x.png"));
    }

    @Test
    void leerConOtro400EsAlmacenamientoNoDisponible() throws IOException {
        var almacen = almacen(p -> Respuesta.de(400, "{\"statusCode\":\"400\",\"error\":\"invalid\"}"));

        assertNoDisponible(assertThrows(ApiException.class, () -> almacen.leer("x.png")));
    }

    @Test
    void leerConError500EsAlmacenamientoNoDisponible() throws IOException {
        var almacen = almacen(p -> Respuesta.de(500, "boom"));

        assertNoDisponible(assertThrows(ApiException.class, () -> almacen.leer("x.png")));
    }

    @Test
    void leerConTimeoutEsAlmacenamientoNoDisponible() throws IOException {
        var almacen = almacen(p -> {
            try {
                Thread.sleep(1500);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
            return new Respuesta(200, new byte[] {1});
        }, Duration.ofMillis(200));

        assertNoDisponible(assertThrows(ApiException.class, () -> almacen.leer("x.png")));
    }

    // --- listar ---

    private static String paginaDe(int desde, int cantidad) {
        var items = new ArrayList<String>();
        for (int i = desde; i < desde + cantidad; i++) items.add("{\"name\":\"n" + i + ".jpg\",\"id\":\"x\"}");
        return "[" + String.join(",", items) + "]";
    }

    @Test
    void listarPidePorPrefijoYDevuelveLasClavesCompletas() throws IOException {
        var almacen = almacen(p -> Respuesta.de(200, "[{\"name\":\"a.jpg\"},{\"name\":\"b.jpg\"}]"));

        Set<String> claves = almacen.listar("mini");

        assertEquals(Set.of("mini/a.jpg", "mini/b.jpg"), claves);
        assertEquals(1, pedidos.size());
        var pedido = pedidos.getFirst();
        assertEquals("POST", pedido.metodo());
        assertEquals("/storage/v1/object/list/anuncios", pedido.ruta());
        assertEquals("application/json", pedido.tipo());
        assertEquals(CLAVE, pedido.apikey());
        assertEquals("Bearer " + CLAVE, pedido.autorizacion());
        assertEquals("{\"prefix\":\"mini\",\"limit\":1000,\"offset\":0,"
                + "\"sortBy\":{\"column\":\"name\",\"order\":\"asc\"}}", pedido.texto());
    }

    @Test
    void listarPaginaDeAMilHastaUnaPaginaCorta() throws IOException {
        var almacen = almacen(p -> p.texto().contains("\"offset\":0")
                ? Respuesta.de(200, paginaDe(0, 1000))
                : Respuesta.de(200, paginaDe(1000, 3)));

        Set<String> claves = almacen.listar("mini");

        assertEquals(1003, claves.size());
        assertTrue(claves.contains("mini/n0.jpg"));
        assertTrue(claves.contains("mini/n1002.jpg"));
        assertEquals(2, pedidos.size());
        assertTrue(pedidos.get(0).texto().contains("\"offset\":0"));
        assertTrue(pedidos.get(1).texto().contains("\"offset\":1000"));
    }

    @Test
    void listarSinItemsDevuelveUnConjuntoVacio() throws IOException {
        var almacen = almacen(p -> Respuesta.de(200, "[]"));

        assertEquals(Set.of(), almacen.listar("mini"));
        assertEquals(1, pedidos.size());
    }

    @Test
    void listarIgnoraLasEntradasSinNombre() throws IOException {
        var almacen = almacen(p -> Respuesta.de(200, "[{\"id\":\"1\"},{\"name\":\"a.jpg\"},{\"name\":null},{\"name\":\"\"}]"));

        assertEquals(Set.of("mini/a.jpg"), almacen.listar("mini"));
    }

    @Test
    void listarConError503EsAlmacenamientoNoDisponible() throws IOException {
        var almacen = almacen(p -> Respuesta.de(503, "no"));

        assertNoDisponible(assertThrows(ApiException.class, () -> almacen.listar("mini")));
    }

    // --- los metodos de siempre ---

    @Test
    void guardarSigueHaciendoPostConElTipoDado() throws IOException {
        var almacen = almacen(p -> Respuesta.de(200, "{}"));

        almacen.guardar("mini/a.jpg", new byte[] {1, 2, 3}, "image/jpeg");

        var pedido = pedidos.getFirst();
        assertEquals("POST", pedido.metodo());
        assertEquals("/storage/v1/object/anuncios/mini/a.jpg", pedido.ruta());
        assertEquals("image/jpeg", pedido.tipo());
        assertArrayEquals(new byte[] {1, 2, 3}, pedido.cuerpo());
    }

    @Test
    void enlaceTemporalSigueFirmandoYArmaLaUrl() throws IOException {
        var almacen = almacen(p -> Respuesta.de(200, "{\"signedURL\":\"/object/sign/anuncios/a.png?token=t\"}"));

        String enlace = almacen.enlaceTemporal("a.png");

        assertTrue(enlace.endsWith("/storage/v1/object/sign/anuncios/a.png?token=t"));
        assertEquals("/storage/v1/object/sign/anuncios/a.png", pedidos.getFirst().ruta());
        assertEquals("{\"expiresIn\":3600}", pedidos.getFirst().texto());
    }

    @Test
    void borrarSigueHaciendoDelete() throws IOException {
        var almacen = almacen(p -> Respuesta.de(200, "{}"));

        almacen.borrar("a.png");

        assertEquals("DELETE", pedidos.getFirst().metodo());
        assertEquals("/storage/v1/object/anuncios/a.png", pedidos.getFirst().ruta());
    }

    /**
     * Spring crea el bean con los tres valores de configuracion aunque la clase tenga otro constructor de paquete
     * (el del timeout). Sin base de datos, sin red y sin el contexto completo de la aplicacion.
     */
    @Test
    void springCreaElBeanConLasPropiedadesDeStorage() {
        new org.springframework.boot.test.context.runner.ApplicationContextRunner()
                .withUserConfiguration(SupabaseAlmacenImagenes.class)
                .withPropertyValues("app.anuncios.storage.url=http://localhost:1",
                        "app.anuncios.storage.key=clave-de-prueba",
                        "app.anuncios.storage.bucket=anuncios-prueba")
                .run(contexto -> {
                    org.junit.jupiter.api.Assertions.assertNull(contexto.getStartupFailure());
                    assertTrue(contexto.getBean(AlmacenImagenes.class) instanceof SupabaseAlmacenImagenes);
                });
    }

    private static void assertNoDisponible(ApiException error) {
        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, error.getStatus());
        assertEquals("ALMACENAMIENTO_NO_DISPONIBLE", error.getCode());
    }
}
