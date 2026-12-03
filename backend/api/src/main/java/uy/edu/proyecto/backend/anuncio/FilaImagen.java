package uy.edu.proyecto.backend.anuncio;

/** Una imagen de una novedad publicada: su id, el de la novedad y la clave del original en Storage. */
public record FilaImagen(long idImagen, long idAnuncio, String referencia) { }
