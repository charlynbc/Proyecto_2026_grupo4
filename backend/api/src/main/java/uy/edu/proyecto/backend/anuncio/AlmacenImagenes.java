package uy.edu.proyecto.backend.anuncio;

public interface AlmacenImagenes {
    void guardar(String referencia, byte[] contenido, String tipo);
    String enlaceTemporal(String referencia);
    void borrar(String referencia);

    /** El contenido del objeto; {@link ImagenNoEncontradaException} si no existe. */
    byte[] leer(String referencia);

    /** Las claves completas de los objetos cuyo nombre empieza con {@code prefijo + "/"}. */
    java.util.Set<String> listar(String prefijo);
}
