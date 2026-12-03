package uy.edu.proyecto.backend.anuncio;

import java.time.Duration;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpStatus;
import uy.edu.proyecto.backend.anuncio.RellenadorMiniaturas.Modo;
import uy.edu.proyecto.backend.exception.ApiException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

/** El rellenado de miniaturas con el almacen y la base simulados; nunca toca un Storage ni una base reales. */
class RellenadorMiniaturasTest {
    private static final String CLAVE_DE_PRUEBA = "clave-secreta-123";

    private final AlmacenImagenes almacen = mock(AlmacenImagenes.class);
    private final ImagenesPublicadas imagenes = mock(ImagenesPublicadas.class);

    private static FilaImagen fila(long id, long anuncio, String referencia) {
        return new FilaImagen(id, anuncio, referencia);
    }

    private void filas(FilaImagen... filas) {
        when(imagenes.pendientes(0L)).thenReturn(List.of(filas));
        for (var f : filas) when(imagenes.sigueExistiendo(f.idImagen())).thenReturn(true);
    }

    private void existentes(String... claves) {
        when(almacen.listar("mini")).thenReturn(Set.of(claves));
    }

    private InformeMiniaturas correr(Modo modo) {
        return correr(modo, null, 0L);
    }

    private InformeMiniaturas correr(Modo modo, Integer limite, long desdeId) {
        return new RellenadorMiniaturas(almacen, imagenes, modo, limite, desdeId, Duration.ZERO).ejecutar();
    }

    private static ApiException caida() {
        return new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "ALMACENAMIENTO_NO_DISPONIBLE",
                "http://storage.example/object?apikey=" + CLAVE_DE_PRUEBA);
    }

    // --- modo de prueba ---

    @Test
    void enModoPruebaCuentaPeroNoLeeNiGuardaNiBorra() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"), fila(3, 11, "c.jpg"));
        existentes("mini/a.jpg");

        var informe = correr(Modo.PRUEBA);

        assertEquals(3, informe.revisadas());
        assertEquals(1, informe.yaTenian());
        assertEquals(2, informe.aCrear());
        assertEquals(0, informe.incidencias().size());
        verify(almacen).listar("mini");
        verifyNoMoreInteractions(almacen);
        verify(imagenes, never()).sigueExistiendo(org.mockito.ArgumentMatchers.anyLong());
    }

    // --- modo real ---

    @Test
    void enModoRealSubeLaMiniaturaConLaClaveYElTipoEsperados() {
        filas(fila(1, 10, "3f2b9c.png"));
        existentes();
        when(almacen.leer("3f2b9c.png")).thenReturn(ImagenesDePrueba.jpeg(1600, 800));

        var informe = correr(Modo.REAL);

        var bytes = ArgumentCaptor.forClass(byte[].class);
        verify(almacen).guardar(eq("mini/3f2b9c.jpg"), bytes.capture(), eq("image/jpeg"));
        var medidas = ImagenesDePrueba.dimensiones(bytes.getValue());
        assertEquals(640, medidas.width);
        assertEquals(320, medidas.height);
        assertEquals(1, informe.aCrear());
        assertEquals(0, informe.yaTenian());
        verify(almacen, never()).borrar(anyString());
    }

    @Test
    void laClaveEsLaDeMiniaturasReferencia() {
        filas(fila(1, 10, "uuid-1.webp"));
        existentes();
        when(almacen.leer("uuid-1.webp")).thenReturn(ImagenesDePrueba.png(700, 700));

        correr(Modo.REAL);

        verify(almacen).guardar(eq(Miniaturas.referencia("uuid-1.webp")), any(), eq("image/jpeg"));
        assertEquals("mini/uuid-1.jpg", Miniaturas.referencia("uuid-1.webp"));
    }

    @Test
    void saltea_lasQueYaTienenMiniatura() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"));
        existentes("mini/a.jpg");
        when(almacen.leer("b.png")).thenReturn(ImagenesDePrueba.png(900, 900));

        var informe = correr(Modo.REAL);

        verify(almacen, never()).leer("a.png");
        verify(almacen, never()).guardar(eq("mini/a.jpg"), any(), anyString());
        verify(almacen).guardar(eq("mini/b.jpg"), any(), eq("image/jpeg"));
        assertEquals(1, informe.yaTenian());
        assertEquals(1, informe.aCrear());
    }

    @Test
    void unOriginalAusenteSeRegistraYSigueConLaSiguiente() {
        filas(fila(1, 10, "a.png"), fila(2, 11, "b.png"));
        existentes();
        when(almacen.leer("a.png")).thenThrow(new ImagenNoEncontradaException("falta"));
        when(almacen.leer("b.png")).thenReturn(ImagenesDePrueba.png(900, 900));

        var informe = correr(Modo.REAL);

        assertEquals(1, informe.originalNoEncontrado());
        assertEquals(1, informe.aCrear());
        assertEquals(List.of(new InformeMiniaturas.Incidencia(1, 10, "a.png", "original no encontrado")),
                informe.incidencias());
        verify(almacen, never()).guardar(eq("mini/a.jpg"), any(), anyString());
    }

    @Test
    void unOriginalQueNoSeDecodificaSeRegistraYNoSeSube() {
        filas(fila(1, 10, "a.png"));
        existentes();
        when(almacen.leer("a.png")).thenReturn(new byte[] {1, 2, 3, 4, 5, 6, 7, 8});

        var informe = correr(Modo.REAL);

        assertEquals(1, informe.noDecodificables());
        assertEquals(0, informe.aCrear());
        assertEquals("no se pudo decodificar el original", informe.incidencias().getFirst().motivo());
        verify(almacen, never()).guardar(anyString(), any(), anyString());
    }

    @Test
    void unaFallaAlLeerSeReintentaYSeRecupera() {
        filas(fila(1, 10, "a.png"));
        existentes();
        when(almacen.leer("a.png")).thenThrow(caida()).thenReturn(ImagenesDePrueba.png(800, 800));

        var informe = correr(Modo.REAL);

        verify(almacen, times(2)).leer("a.png");
        verify(almacen).guardar(eq("mini/a.jpg"), any(), eq("image/jpeg"));
        assertEquals(1, informe.aCrear());
        assertTrue(informe.incidencias().isEmpty());
    }

    @Test
    void siLaLecturaFallaDosVecesSeRegistraYSigueConLaSiguiente() {
        filas(fila(1, 10, "a.png"), fila(2, 11, "b.png"));
        existentes();
        when(almacen.leer("a.png")).thenThrow(caida());
        when(almacen.leer("b.png")).thenReturn(ImagenesDePrueba.png(800, 800));

        var informe = correr(Modo.REAL);

        verify(almacen, times(2)).leer("a.png");
        assertEquals(1, informe.erroresInfraestructura());
        assertEquals(1, informe.aCrear());
        assertEquals("no se pudo leer el original (ApiException)", informe.incidencias().getFirst().motivo());
    }

    @Test
    void unaFallaAlSubirSeReintentaYSeRecupera() {
        filas(fila(1, 10, "a.png"));
        existentes();
        when(almacen.leer("a.png")).thenReturn(ImagenesDePrueba.png(800, 800));
        org.mockito.Mockito.doThrow(caida()).doNothing().when(almacen).guardar(anyString(), any(), anyString());

        var informe = correr(Modo.REAL);

        verify(almacen, times(2)).guardar(eq("mini/a.jpg"), any(), eq("image/jpeg"));
        assertEquals(1, informe.aCrear());
        assertEquals(0, informe.fallosAlSubir());
    }

    @Test
    void siLaSubidaFallaDosVecesSeCuentaComoFalloAlSubir() {
        filas(fila(1, 10, "a.png"));
        existentes();
        when(almacen.leer("a.png")).thenReturn(ImagenesDePrueba.png(800, 800));
        org.mockito.Mockito.doThrow(caida()).when(almacen).guardar(anyString(), any(), anyString());

        var informe = correr(Modo.REAL);

        verify(almacen, times(2)).guardar(eq("mini/a.jpg"), any(), eq("image/jpeg"));
        assertEquals(1, informe.fallosAlSubir());
        assertEquals(0, informe.aCrear());
        assertEquals("no se pudo subir la miniatura (ApiException)", informe.incidencias().getFirst().motivo());
    }

    @Test
    void unaImagenQueDesapareceAntesDeLeerNoSeProcesa() {
        filas(fila(1, 10, "a.png"));
        existentes();
        when(imagenes.sigueExistiendo(1L)).thenReturn(false);

        var informe = correr(Modo.REAL);

        verify(almacen, never()).leer(anyString());
        assertEquals("la imagen ya no existe", informe.incidencias().getFirst().motivo());
        assertEquals(0, informe.aCrear());
    }

    @Test
    void unaImagenQueDesapareceJustoAntesDeSubirNoSeSube() {
        filas(fila(1, 10, "a.png"));
        existentes();
        when(imagenes.sigueExistiendo(1L)).thenReturn(true, false);
        when(almacen.leer("a.png")).thenReturn(ImagenesDePrueba.png(800, 800));

        var informe = correr(Modo.REAL);

        verify(almacen, never()).guardar(anyString(), any(), anyString());
        verify(imagenes, times(2)).sigueExistiendo(1L);
        assertEquals("la imagen ya no existe", informe.incidencias().getFirst().motivo());
        assertEquals(0, informe.aCrear());
    }

    @Test
    void unOutOfMemoryErrorNoCortaLaCorrida() {
        filas(fila(1, 10, "a.png"), fila(2, 11, "b.png"));
        existentes();
        when(almacen.leer("a.png")).thenThrow(new OutOfMemoryError("sin memoria"));
        when(almacen.leer("b.png")).thenReturn(ImagenesDePrueba.png(800, 800));

        var informe = correr(Modo.REAL);

        verify(almacen).guardar(eq("mini/b.jpg"), any(), eq("image/jpeg"));
        assertEquals(1, informe.aCrear());
        assertEquals(1, informe.erroresInfraestructura());
        assertEquals("error inesperado (OutOfMemoryError)", informe.incidencias().getFirst().motivo());
    }

    // --- limite y desde-id ---

    @Test
    void elLimiteCortaTrasNAImagenesACrear() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"), fila(3, 10, "c.png"),
                fila(4, 10, "d.png"), fila(5, 10, "e.png"));
        existentes("mini/a.jpg");
        when(almacen.leer(anyString())).thenReturn(ImagenesDePrueba.png(800, 800));

        var informe = correr(Modo.REAL, 2, 0L);

        verify(almacen).guardar(eq("mini/b.jpg"), any(), anyString());
        verify(almacen).guardar(eq("mini/c.jpg"), any(), anyString());
        verify(almacen, never()).leer("d.png");
        assertEquals(2, informe.aCrear());
        assertEquals(1, informe.yaTenian());
        assertEquals(3, informe.revisadas());
    }

    @Test
    void elLimiteTambienCuentaEnModoPrueba() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"), fila(3, 10, "c.png"));
        existentes();

        var informe = correr(Modo.PRUEBA, 1, 0L);

        assertEquals(1, informe.aCrear());
        assertEquals(1, informe.revisadas());
    }

    @Test
    void elDesdeIdSePasaALaConsulta() {
        when(imagenes.pendientes(77L)).thenReturn(List.of());
        existentes();

        var informe = correr(Modo.PRUEBA, null, 77L);

        verify(imagenes).pendientes(77L);
        assertEquals(0, informe.revisadas());
    }

    // --- informe ---

    @Test
    void elInformeTraeLosValoresExactos() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"), fila(3, 11, "c.png"),
                fila(4, 11, "d.png"), fila(5, 12, "e.png"));
        existentes("mini/a.jpg");
        when(almacen.leer("b.png")).thenReturn(ImagenesDePrueba.png(800, 800));
        when(almacen.leer("c.png")).thenThrow(new ImagenNoEncontradaException("falta"));
        when(almacen.leer("d.png")).thenReturn(new byte[] {9, 9, 9});
        when(almacen.leer("e.png")).thenReturn(ImagenesDePrueba.png(800, 800));
        org.mockito.Mockito.doNothing().doThrow(caida()).when(almacen).guardar(anyString(), any(), anyString());

        var informe = correr(Modo.REAL);

        assertEquals(5, informe.revisadas());
        assertEquals(1, informe.yaTenian());
        assertEquals(1, informe.aCrear());
        assertEquals(1, informe.originalNoEncontrado());
        assertEquals(1, informe.noDecodificables());
        assertEquals(1, informe.fallosAlSubir());
        assertTrue(informe.hayErrores());
    }

    @Test
    void sinDatosSensiblesEnElInformeNiEnLasIncidencias() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"));
        existentes();
        when(almacen.leer("a.png")).thenThrow(caida());
        when(almacen.leer("b.png")).thenReturn(ImagenesDePrueba.png(800, 800));
        org.mockito.Mockito.doThrow(caida()).when(almacen).guardar(anyString(), any(), anyString());

        String texto = correr(Modo.REAL).texto();

        assertFalse(texto.contains("http"));
        assertFalse(texto.contains("apikey"));
        assertFalse(texto.contains(CLAVE_DE_PRUEBA));
    }

    @Test
    void unaSegundaCorridaConElListadoActualizadoNoCreaNada() {
        filas(fila(1, 10, "a.png"), fila(2, 10, "b.png"));
        when(almacen.listar("mini")).thenReturn(Set.of(), Set.of("mini/a.jpg", "mini/b.jpg"));
        when(almacen.leer(anyString())).thenReturn(ImagenesDePrueba.png(800, 800));

        var primera = correr(Modo.REAL);
        var segunda = correr(Modo.REAL);

        assertEquals(2, primera.aCrear());
        assertEquals(0, segunda.aCrear());
        assertEquals(2, segunda.yaTenian());
        verify(almacen, times(2)).guardar(anyString(), any(), anyString());
    }

    @Test
    void siFallaElListadoInicialLaCorridaTermina() {
        filas(fila(1, 10, "a.png"));
        when(almacen.listar("mini")).thenThrow(caida());

        assertThrows(ApiException.class, () -> correr(Modo.REAL));
        verify(almacen, never()).guardar(anyString(), any(), anyString());
    }
}
