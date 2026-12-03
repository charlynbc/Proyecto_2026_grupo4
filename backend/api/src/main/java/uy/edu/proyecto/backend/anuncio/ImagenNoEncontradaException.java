package uy.edu.proyecto.backend.anuncio;

/** El objeto pedido no esta en Storage. No es una caida del servicio: el original simplemente no existe. */
public class ImagenNoEncontradaException extends RuntimeException {
    public ImagenNoEncontradaException(String mensaje) {
        super(mensaje);
    }
}
