package uy.edu.proyecto.backend.anuncio;

import java.util.List;

/** Las imagenes de las novedades publicadas, de solo lectura. */
public interface ImagenesPublicadas {
    /**
     * Las imagenes con id mayor o igual a {@code desdeId}, ordenadas por novedad, orden e id, sin las que esperan
     * a que se borre su archivo.
     */
    List<FilaImagen> pendientes(long desdeId);

    /** Si la imagen sigue en una novedad y no espera a que se borre su archivo. */
    boolean sigueExistiendo(long idImagen);
}
