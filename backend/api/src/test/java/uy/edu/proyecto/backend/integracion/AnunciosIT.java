package uy.edu.proyecto.backend.integracion;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import uy.edu.proyecto.backend.anuncio.AlmacenImagenes;
import uy.edu.proyecto.backend.exception.ApiException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.startsWith;
import static org.mockito.Mockito.clearInvocations;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/** RF-28 y RF-07 por HTTP y PostgreSQL real; Storage se sustituye por un doble. */
class AnunciosIT extends BaseIntegracionIT {
    private static final byte[] PNG = Base64.getDecoder().decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l5sAAAAASUVORK5CYII=");
    private static final String DATOS_TEXTO = """
            {"titulo":"Campaña de vacunación","texto":"**Comienza** el lunes","vigenteHasta":"2099-01-01T00:00:00Z"}
            """;
    private static final String DATOS_SIN_TEXTO = """
            {"titulo":"Campaña de vacunación","vigenteHasta":"2099-01-01T00:00:00Z"}
            """;

    @MockitoBean
    AlmacenImagenes almacen;

    @BeforeEach
    void enlacesTemporales() {
        when(almacen.enlaceTemporal(anyString()))
                .thenAnswer(llamada -> "https://imagenes.test/" + llamada.getArgument(0));
    }

    @Test
    void administradorPublicaYSocioConsultaPortadaYDetalle() throws Exception {
        String admin = tokenEmpleado(ciAdmin);
        String socio = tokenSocio(ciSocio1);

        Respuesta publicada = publicar(admin, DATOS_TEXTO, PNG, PNG);
        assertEquals(201, publicada.estado(), publicada.cuerpo());
        long id = publicada.json().path("id").asLong();
        assertEquals("/api/anuncios/" + id,
                publicada.cabeceras().firstValue("location").orElse(null));
        assertEquals(2, publicada.json().path("imagenes").size());
        assertEquals(0, publicada.json().path("imagenes").get(0).path("orden").asInt());
        assertEquals(1, publicada.json().path("imagenes").get(1).path("orden").asInt());

        assertEquals(1, jdbc.queryForObject(
                "SELECT count(*) FROM anuncio WHERE id_anuncio = ? AND id_administrador = ? "
                        + "AND titulo = ? AND texto = ?", Integer.class,
                id, idAdmin, "Campaña de vacunación", "**Comienza** el lunes"));
        assertEquals(2, jdbc.queryForObject(
                "SELECT count(*) FROM imagen_anuncio WHERE id_anuncio = ?", Integer.class, id));

        Respuesta lista = get("/api/anuncios?size=5", socio);
        assertEquals(200, lista.estado(), lista.cuerpo());
        assertEquals(1, lista.json().path("total").asInt());
        assertEquals(id, lista.json().path("items").get(0).path("id").asLong());
        assertTrue(lista.json().path("items").get(0).path("imagenPortada")
                .path("url").asString().startsWith("https://imagenes.test/"));

        Respuesta detalle = get("/api/anuncios/" + id, socio);
        assertEquals(200, detalle.estado(), detalle.cuerpo());
        assertEquals("**Comienza** el lunes", detalle.json().path("texto").asString());
        assertNotNull(detalle.json().path("publicadoEn").asString());
        assertEquals(2, detalle.json().path("imagenes").size());
    }

    @Test
    void publicarSubeLaMiniaturaYLaListaYElDetalleTraenSuUrlFirmada() throws Exception {
        desplazarIdsDeAnuncios();
        String socio = tokenSocio(ciSocio1);

        Respuesta publicada = publicar(tokenEmpleado(ciAdmin), DATOS_TEXTO, PNG, PNG);
        assertEquals(201, publicada.estado(), publicada.cuerpo());
        long id = publicada.json().path("id").asLong();
        assertEquals(41, id);
        var imagenIds = jdbc.queryForList(
                "SELECT id_imagen FROM imagen_anuncio WHERE id_anuncio = ? ORDER BY orden", Long.class, id);
        assertEquals(List.of(701L, 702L), imagenIds);
        var referencias = jdbc.queryForList(
                "SELECT referencia_archivo FROM imagen_anuncio WHERE id_anuncio = ? ORDER BY orden", String.class, id);
        String mini0 = miniatura(referencias.get(0));
        String mini1 = miniatura(referencias.get(1));
        verify(almacen).guardar(eq(mini0), any(), eq("image/jpeg"));
        verify(almacen).guardar(eq(mini1), any(), eq("image/jpeg"));
        // En la base solo estan los originales.
        assertEquals(0, jdbc.queryForObject(
                "SELECT count(*) FROM imagen_anuncio WHERE referencia_archivo LIKE 'mini/%'", Integer.class));

        var imagenPublicada = publicada.json().path("imagenes").get(0);
        assertEquals("https://imagenes.test/" + mini0, imagenPublicada.path("urlMiniatura").asString());

        var portada = get("/api/anuncios?size=5", socio).json().path("items").get(0).path("imagenPortada");
        assertEquals(701, portada.path("id").asLong());
        assertEquals("https://imagenes.test/" + referencias.get(0), portada.path("url").asString());
        assertTrue(portada.has("urlMiniatura"));
        assertEquals("https://imagenes.test/" + mini0, portada.path("urlMiniatura").asString());

        var imagenes = get("/api/anuncios/" + id, socio).json().path("imagenes");
        assertEquals(2, imagenes.size());
        assertEquals(702, imagenes.get(1).path("id").asLong());
        assertEquals("https://imagenes.test/" + referencias.get(1), imagenes.get(1).path("url").asString());
        assertEquals("https://imagenes.test/" + mini1, imagenes.get(1).path("urlMiniatura").asString());
    }

    @Test
    void siNoSeFirmaLaMiniaturaUrlMiniaturaEsNulaPeroFiguraYTodoResponde200() throws Exception {
        desplazarIdsDeAnuncios();
        String socio = tokenSocio(ciSocio1);
        when(almacen.enlaceTemporal(startsWith("mini/"))).thenThrow(new ApiException(
                HttpStatus.SERVICE_UNAVAILABLE, "ALMACENAMIENTO_NO_DISPONIBLE", "No se pudo acceder a las imágenes"));

        Respuesta publicada = publicar(tokenEmpleado(ciAdmin), DATOS_TEXTO, PNG);
        assertEquals(201, publicada.estado(), publicada.cuerpo());
        long id = publicada.json().path("id").asLong();
        assertTrue(publicada.json().path("imagenes").get(0).has("urlMiniatura"));
        assertTrue(publicada.json().path("imagenes").get(0).path("urlMiniatura").isNull());

        Respuesta lista = get("/api/anuncios?size=5", socio);
        assertEquals(200, lista.estado(), lista.cuerpo());
        var portada = lista.json().path("items").get(0).path("imagenPortada");
        assertTrue(portada.path("url").asString().startsWith("https://imagenes.test/"));
        assertTrue(portada.has("urlMiniatura"));
        assertTrue(portada.path("urlMiniatura").isNull());

        Respuesta detalle = get("/api/anuncios/" + id, socio);
        assertEquals(200, detalle.estado(), detalle.cuerpo());
        assertTrue(detalle.json().path("imagenes").get(0).has("urlMiniatura"));
        assertTrue(detalle.json().path("imagenes").get(0).path("urlMiniatura").isNull());
    }

    @Test
    void listaDeGestionTraeLaPortadaConSuMiniaturaFirmadaYSinFirmarElOriginal() throws Exception {
        desplazarIdsDeAnuncios();
        String admin = tokenEmpleado(ciAdmin);
        long conImagenes = publicar(admin, DATOS_TEXTO, PNG, PNG).json().path("id").asLong();
        long sinImagenes = publicar(admin, DATOS_TEXTO).json().path("id").asLong();
        var referencias = jdbc.queryForList(
                "SELECT referencia_archivo FROM imagen_anuncio WHERE id_anuncio = ? ORDER BY orden", String.class,
                conImagenes);
        clearInvocations(almacen);

        Respuesta lista = get("/api/admin/anuncios", admin);

        assertEquals(200, lista.estado(), lista.cuerpo());
        assertEquals(2, lista.json().size());
        var primera = lista.json().get(1);
        var segunda = lista.json().get(0);
        assertEquals(sinImagenes, segunda.path("id").asLong());
        assertTrue(segunda.has("imagenPortada"));
        assertTrue(segunda.path("imagenPortada").isNull());
        assertEquals(conImagenes, primera.path("id").asLong());
        assertEquals(701, primera.path("imagenPortada").path("id").asLong());
        assertEquals("https://imagenes.test/" + miniatura(referencias.get(0)),
                primera.path("imagenPortada").path("urlMiniatura").asString());
        assertEquals(2, primera.path("imagenPortada").size());
        verify(almacen).enlaceTemporal(miniatura(referencias.get(0)));
        verifyNoMoreInteractions(almacen);
    }

    @Test
    void listaDeGestionConMiniaturaSinFirmarTraeIdYUrlNula() throws Exception {
        desplazarIdsDeAnuncios();
        String admin = tokenEmpleado(ciAdmin);
        publicar(admin, DATOS_TEXTO, PNG);
        when(almacen.enlaceTemporal(startsWith("mini/"))).thenThrow(new ApiException(
                HttpStatus.SERVICE_UNAVAILABLE, "ALMACENAMIENTO_NO_DISPONIBLE", "No se pudo acceder a las imágenes"));

        Respuesta lista = get("/api/admin/anuncios", admin);

        assertEquals(200, lista.estado(), lista.cuerpo());
        var portada = lista.json().get(0).path("imagenPortada");
        assertEquals(701, portada.path("id").asLong());
        assertTrue(portada.has("urlMiniatura"));
        assertTrue(portada.path("urlMiniatura").isNull());
    }

    @Test
    void elDetalleDeGestionNoCambiaSuRespuesta() throws Exception {
        String admin = tokenEmpleado(ciAdmin);
        long id = publicar(admin, DATOS_TEXTO, PNG).json().path("id").asLong();

        Respuesta detalle = get("/api/admin/anuncios/" + id, admin);

        assertEquals(200, detalle.estado(), detalle.cuerpo());
        assertEquals(id, detalle.json().path("id").asLong());
        assertEquals("VIGENTE", detalle.json().path("estado").asString());
        assertEquals(1, detalle.json().path("imagenes").size());
        assertTrue(detalle.json().path("imagenPortada").isMissingNode());
    }

    private static String miniatura(String referenciaOriginal) {
        return "mini/" + referenciaOriginal.substring(0, referenciaOriginal.lastIndexOf('.')) + ".jpg";
    }

    @Test
    void rechazaAnonimosYSociosAlPublicarSinGuardarFilas() throws Exception {
        assertEquals(401, publicar(null, DATOS_TEXTO, PNG).estado());
        assertEquals(403, publicar(tokenSocio(ciSocio1), DATOS_TEXTO, PNG).estado());
        assertEquals(0, contar("anuncio"));
    }

    @Test
    void publicaYConsultaAnuncioSoloConTextoSinUsarStorage() throws Exception {
        String socio = tokenSocio(ciSocio1);
        Respuesta publicada = publicar(tokenEmpleado(ciAdmin), DATOS_TEXTO);
        assertEquals(201, publicada.estado(), publicada.cuerpo());
        long id = publicada.json().path("id").asLong();
        assertTrue(publicada.json().path("imagenes").isArray());
        assertEquals(0, publicada.json().path("imagenes").size());
        assertEquals(1, contar("anuncio"));
        assertEquals(0, contar("imagen_anuncio"));

        Respuesta lista = get("/api/anuncios", socio);
        assertEquals(200, lista.estado(), lista.cuerpo());
        var tarjeta = lista.json().path("items").get(0);
        assertEquals(id, tarjeta.path("id").asLong());
        assertTrue(tarjeta.path("imagenPortada").isNull());

        Respuesta detalle = get("/api/anuncios/" + id, socio);
        assertEquals(200, detalle.estado(), detalle.cuerpo());
        assertEquals("**Comienza** el lunes", detalle.json().path("texto").asString());
        assertTrue(detalle.json().path("imagenes").isArray());
        assertEquals(0, detalle.json().path("imagenes").size());
        verifyNoInteractions(almacen);
    }

    @Test
    void publicaAnuncioSoloConImagen() throws Exception {
        Respuesta publicada = publicar(tokenEmpleado(ciAdmin), DATOS_SIN_TEXTO, PNG);
        assertEquals(201, publicada.estado(), publicada.cuerpo());
        assertTrue(publicada.json().path("texto").isNull());
        assertEquals(1, publicada.json().path("imagenes").size());
        assertEquals(1, contar("anuncio"));
        assertEquals(1, contar("imagen_anuncio"));
    }

    @Test
    void rechazaAnuncioSinTextoNiImagenes() throws Exception {
        Respuesta respuesta = publicar(tokenEmpleado(ciAdmin), DATOS_SIN_TEXTO);
        assertEquals(400, respuesta.estado(), respuesta.cuerpo());
        assertEquals("VALIDACION", respuesta.codigo());
        assertEquals(0, contar("anuncio"));
        verifyNoInteractions(almacen);
    }

    @Test
    void rechazaMasDeCincoImagenesYArchivosDeMasDeCincoMegabytes() throws Exception {
        String admin = tokenEmpleado(ciAdmin);
        Respuesta cantidad = publicar(admin, DATOS_TEXTO, PNG, PNG, PNG, PNG, PNG, PNG);
        assertEquals(400, cantidad.estado(), cantidad.cuerpo());
        assertEquals("VALIDACION", cantidad.codigo());

        Respuesta tamano = publicar(admin, DATOS_TEXTO, new byte[5 * 1024 * 1024 + 1]);
        assertEquals(400, tamano.estado(), tamano.cuerpo());
        assertEquals("IMAGEN_INVALIDA", tamano.codigo());
        assertEquals("Cada imagen admite hasta 5 MB", tamano.json().path("message").asString());
        assertEquals(0, contar("anuncio"));
        verifyNoInteractions(almacen);
    }

    @Test
    void consultaRechazaPaginacionInvalidaYDetalleInexistente() throws Exception {
        String socio = tokenSocio(ciSocio1);
        Respuesta pagina = get("/api/anuncios?size=101", socio);
        assertEquals(400, pagina.estado(), pagina.cuerpo());
        assertEquals("VALIDACION", pagina.codigo());

        Respuesta detalle = get("/api/anuncios/999999", socio);
        assertEquals(404, detalle.estado(), detalle.cuerpo());
        assertEquals("NO_ENCONTRADO", detalle.codigo());
        verifyNoInteractions(almacen);
    }

    @Test
    void devuelve503SiStorageNoPuedeGuardarLaImagen() throws Exception {
        doThrow(new ApiException(HttpStatus.SERVICE_UNAVAILABLE,
                "ALMACENAMIENTO_NO_DISPONIBLE", "No se pudo acceder a las imágenes"))
                .when(almacen).guardar(anyString(), any(), anyString());

        Respuesta respuesta = publicar(tokenEmpleado(ciAdmin), DATOS_TEXTO, PNG);
        assertEquals(503, respuesta.estado(), respuesta.cuerpo());
        assertEquals("ALMACENAMIENTO_NO_DISPONIBLE", respuesta.codigo());
        assertEquals(0, contar("anuncio"));
        assertEquals(0, contar("imagen_anuncio"));
    }

    private Respuesta publicar(String bearer, String datos, byte[]... imagenes)
            throws IOException, InterruptedException {
        String boundary = "ProyectoAnuncio" + System.nanoTime();
        var salida = new ByteArrayOutputStream();
        parte(salida, boundary, "datos", "datos.json", "application/json",
                datos.getBytes(StandardCharsets.UTF_8));
        for (int i = 0; i < imagenes.length; i++) {
            parte(salida, boundary, "imagenes", "imagen-" + i + ".png", "image/png", imagenes[i]);
        }
        salida.writeBytes(("--" + boundary + "--\r\n").getBytes(StandardCharsets.UTF_8));
        var peticion = HttpRequest.newBuilder(URI.create("http://localhost:" + puerto + "/api/anuncios"))
                .timeout(Duration.ofSeconds(30))
                .header("Content-Type", "multipart/form-data; boundary=" + boundary);
        if (bearer != null) peticion.header("Authorization", "Bearer " + bearer);
        var respuesta = http.send(peticion.POST(HttpRequest.BodyPublishers.ofByteArray(salida.toByteArray()))
                .build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
        return new Respuesta(respuesta.statusCode(), respuesta.body(), respuesta.headers());
    }

    private static void parte(ByteArrayOutputStream salida, String boundary, String nombre,
                              String archivo, String tipo, byte[] bytes) {
        salida.writeBytes(("--" + boundary + "\r\n"
                + "Content-Disposition: form-data; name=\"" + nombre + "\"; filename=\""
                + archivo + "\"\r\nContent-Type: " + tipo + "\r\n\r\n")
                .getBytes(StandardCharsets.UTF_8));
        salida.writeBytes(bytes);
        salida.writeBytes("\r\n".getBytes(StandardCharsets.UTF_8));
    }
}
