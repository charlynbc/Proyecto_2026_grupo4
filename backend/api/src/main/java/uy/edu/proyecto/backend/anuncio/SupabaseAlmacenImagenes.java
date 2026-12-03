package uy.edu.proyecto.backend.anuncio;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;
import uy.edu.proyecto.backend.exception.ApiException;

/** Acceso a Storage solo desde el servidor; la clave nunca se entrega a Flutter. */
@Component
public class SupabaseAlmacenImagenes implements AlmacenImagenes {
    private static final Duration TIMEOUT = Duration.ofSeconds(20);
    private static final int PAGINA = 1000;
    private final HttpClient client;
    private final Duration timeout;
    private final ObjectMapper mapper = new ObjectMapper();
    private final String base;
    private final String key;
    private final String bucket;

    @Autowired
    public SupabaseAlmacenImagenes(
            @Value("${app.anuncios.storage.url:}") String url,
            @Value("${app.anuncios.storage.key:}") String key,
            @Value("${app.anuncios.storage.bucket:anuncios}") String bucket) {
        this(url, key, bucket, TIMEOUT);
    }

    /** Con el tiempo de espera a eleccion: lo usan las pruebas. */
    SupabaseAlmacenImagenes(String url, String key, String bucket, Duration timeout) {
        this.timeout = timeout;
        this.client = HttpClient.newBuilder().connectTimeout(timeout).build();
        this.base = url.replaceAll("/+$", "");
        this.key = key;
        this.bucket = bucket;
    }

    @Override
    public void guardar(String referencia, byte[] contenido, String tipo) {
        enviar("POST", "/object/" + bucket + "/" + referencia,
                HttpRequest.BodyPublishers.ofByteArray(contenido), tipo);
    }

    @Override
    public String enlaceTemporal(String referencia) {
        String respuesta = enviar("POST", "/object/sign/" + bucket + "/" + referencia,
                HttpRequest.BodyPublishers.ofString("{\"expiresIn\":3600}"), "application/json");
        try {
            String ruta = mapper.readTree(respuesta).path("signedURL").asText();
            if (!ruta.startsWith("/object/sign/")) throw almacenamiento();
            return base + "/storage/v1" + ruta;
        } catch (RuntimeException error) {
            throw almacenamiento();
        }
    }

    @Override
    public void borrar(String referencia) {
        enviar("DELETE", "/object/" + bucket + "/" + referencia,
                HttpRequest.BodyPublishers.noBody(), null);
    }

    @Override
    public byte[] leer(String referencia) {
        if (base.isBlank() || key == null || key.isBlank()) throw almacenamiento();
        var pedido = HttpRequest.newBuilder(URI.create(base + "/storage/v1/object/authenticated/" + bucket + "/" + referencia))
                .timeout(timeout)
                .header("apikey", key)
                .header("Authorization", "Bearer " + key)
                .GET().build();
        try {
            var respuesta = client.send(pedido, HttpResponse.BodyHandlers.ofByteArray());
            int estado = respuesta.statusCode();
            if (estado / 100 == 2) return respuesta.body();
            if (estado == 404 || (estado == 400 && indicaNoEncontrado(respuesta.body()))) {
                throw new ImagenNoEncontradaException("La imagen no esta en Storage");
            }
            throw almacenamiento();
        } catch (InterruptedException error) {
            Thread.currentThread().interrupt();
            throw almacenamiento();
        } catch (IOException error) {
            throw almacenamiento();
        }
    }

    /** Storage contesta 400 con {"statusCode":"404"} para un objeto ausente. */
    private boolean indicaNoEncontrado(byte[] cuerpo) {
        try {
            return "404".equals(mapper.readTree(new String(cuerpo, java.nio.charset.StandardCharsets.UTF_8))
                    .path("statusCode").asText());
        } catch (RuntimeException error) {
            return false;
        }
    }

    @Override
    public java.util.Set<String> listar(String prefijo) {
        var claves = new java.util.LinkedHashSet<String>();
        for (int desde = 0; ; desde += PAGINA) {
            String cuerpo = "{\"prefix\":" + mapper.writeValueAsString(prefijo) + ",\"limit\":" + PAGINA
                    + ",\"offset\":" + desde + ",\"sortBy\":{\"column\":\"name\",\"order\":\"asc\"}}";
            String respuesta = enviar("POST", "/object/list/" + bucket,
                    HttpRequest.BodyPublishers.ofString(cuerpo), "application/json");
            int items;
            try {
                var pagina = mapper.readTree(respuesta);
                if (!pagina.isArray()) throw almacenamiento();
                items = pagina.size();
                for (var item : pagina) {
                    String nombre = item.path("name").asText("");
                    if (!nombre.isEmpty()) claves.add(prefijo + "/" + nombre);
                }
            } catch (ApiException error) {
                throw error;
            } catch (RuntimeException error) {
                throw almacenamiento();
            }
            if (items < PAGINA) return claves;
        }
    }

    private String enviar(String metodo, String ruta, HttpRequest.BodyPublisher cuerpo, String tipo) {
        if (base.isBlank() || key == null || key.isBlank()) throw almacenamiento();
        var builder = HttpRequest.newBuilder(URI.create(base + "/storage/v1" + ruta))
                .timeout(timeout)
                .header("apikey", key)
                .header("Authorization", "Bearer " + key);
        if (tipo != null) builder.header("Content-Type", tipo);
        try {
            var respuesta = client.send(builder.method(metodo, cuerpo).build(),
                    HttpResponse.BodyHandlers.ofString());
            if (respuesta.statusCode() / 100 != 2) throw almacenamiento();
            return respuesta.body();
        } catch (InterruptedException error) {
            Thread.currentThread().interrupt();
            throw almacenamiento();
        } catch (IOException error) {
            throw almacenamiento();
        }
    }

    private static ApiException almacenamiento() {
        return new ApiException(HttpStatus.SERVICE_UNAVAILABLE,
                "ALMACENAMIENTO_NO_DISPONIBLE", "No se pudo acceder a las imágenes");
    }
}
