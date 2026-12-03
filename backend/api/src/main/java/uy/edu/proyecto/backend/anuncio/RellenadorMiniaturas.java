package uy.edu.proyecto.backend.anuncio;

import java.time.Duration;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.function.Supplier;

/**
 * Genera las miniaturas que faltan de las novedades ya publicadas. Es idempotente: solo agrega objetos
 * {@code mini/} que no existen y nunca modifica ni borra originales. En modo de prueba no lee ni escribe nada.
 *
 * <p>Una imagen que falla no corta la corrida: se registra con el nombre de la clase de la excepcion (nunca su
 * mensaje, que podria traer URLs) y se sigue.</p>
 */
public class RellenadorMiniaturas {
    public enum Modo { PRUEBA, REAL }

    static final String PREFIJO = "mini";

    private final AlmacenImagenes almacen;
    private final ImagenesPublicadas imagenes;
    private final Modo modo;
    private final Integer limite;
    private final long desdeId;
    private final Duration pausaReintento;

    private int revisadas;
    private int yaTenian;
    private int aCrear;
    private int originalNoEncontrado;
    private int noDecodificables;
    private int fallosAlSubir;
    private int erroresInfraestructura;
    private final List<InformeMiniaturas.Incidencia> incidencias = new ArrayList<>();

    public RellenadorMiniaturas(AlmacenImagenes almacen, ImagenesPublicadas imagenes, Modo modo, Integer limite,
                                long desdeId, Duration pausaReintento) {
        this.almacen = almacen;
        this.imagenes = imagenes;
        this.modo = modo;
        this.limite = limite;
        this.desdeId = desdeId;
        this.pausaReintento = pausaReintento;
    }

    /** Una sola corrida por instancia. */
    public InformeMiniaturas ejecutar() {
        long inicio = System.nanoTime();
        var existentes = new HashSet<>(almacen.listar(PREFIJO));
        for (var fila : imagenes.pendientes(desdeId)) {
            String clave = Miniaturas.referencia(fila.referencia());
            if (existentes.contains(clave)) {
                revisadas++;
                yaTenian++;
                continue;
            }
            if (limite != null && aCrear + incidencias.size() >= limite) break;
            revisadas++;
            try {
                if (modo == Modo.PRUEBA) aCrear++;
                else if (procesar(fila, clave)) existentes.add(clave);
            } catch (Throwable error) {
                erroresInfraestructura++;
                incidencia(fila, "error inesperado (" + error.getClass().getSimpleName() + ")");
            }
        }
        return new InformeMiniaturas(modo, revisadas, yaTenian, aCrear, originalNoEncontrado, noDecodificables,
                fallosAlSubir, erroresInfraestructura, Duration.ofNanos(System.nanoTime() - inicio),
                List.copyOf(incidencias));
    }

    /** Crea la miniatura de una imagen. Devuelve true si quedo subida. */
    private boolean procesar(FilaImagen fila, String clave) {
        if (!imagenes.sigueExistiendo(fila.idImagen())) {
            incidencia(fila, "la imagen ya no existe");
            return false;
        }
        byte[] original;
        try {
            original = conReintento(() -> almacen.leer(fila.referencia()));
        } catch (ImagenNoEncontradaException error) {
            originalNoEncontrado++;
            incidencia(fila, "original no encontrado");
            return false;
        } catch (RuntimeException error) {
            erroresInfraestructura++;
            incidencia(fila, "no se pudo leer el original (" + error.getClass().getSimpleName() + ")");
            return false;
        }
        var miniatura = Miniaturas.generar(original);
        if (miniatura.isEmpty()) {
            noDecodificables++;
            incidencia(fila, "no se pudo decodificar el original");
            return false;
        }
        // Entre leer y subir la novedad pudo eliminarse: no se deja una miniatura sin original.
        if (!imagenes.sigueExistiendo(fila.idImagen())) {
            incidencia(fila, "la imagen ya no existe");
            return false;
        }
        try {
            conReintento(() -> {
                almacen.guardar(clave, miniatura.get(), "image/jpeg");
                return null;
            });
        } catch (RuntimeException error) {
            fallosAlSubir++;
            incidencia(fila, "no se pudo subir la miniatura (" + error.getClass().getSimpleName() + ")");
            return false;
        }
        aCrear++;
        return true;
    }

    /** Un reintento ante una falla de infraestructura; la ausencia del original no se reintenta. */
    private <T> T conReintento(Supplier<T> accion) {
        try {
            return accion.get();
        } catch (ImagenNoEncontradaException error) {
            throw error;
        } catch (RuntimeException error) {
            if (!pausaReintento.isZero()) {
                try {
                    Thread.sleep(pausaReintento.toMillis());
                } catch (InterruptedException interrumpido) {
                    Thread.currentThread().interrupt();
                }
            }
            return accion.get();
        }
    }

    private void incidencia(FilaImagen fila, String motivo) {
        incidencias.add(new InformeMiniaturas.Incidencia(fila.idImagen(), fila.idAnuncio(), fila.referencia(), motivo));
    }
}
