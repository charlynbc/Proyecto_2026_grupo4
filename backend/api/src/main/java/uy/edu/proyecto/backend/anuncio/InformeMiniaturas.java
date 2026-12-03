package uy.edu.proyecto.backend.anuncio;

import java.time.Duration;
import java.util.List;
import uy.edu.proyecto.backend.anuncio.RellenadorMiniaturas.Modo;

/**
 * Lo que hizo (o haria) una corrida. {@code aCrear} es lo que se crearia en modo de prueba y lo que se creo en
 * modo real. No lleva URLs, claves ni datos personales.
 */
public record InformeMiniaturas(Modo modo, int revisadas, int yaTenian, int aCrear, int originalNoEncontrado,
                                int noDecodificables, int fallosAlSubir, int erroresInfraestructura,
                                Duration duracion, List<Incidencia> incidencias) {

    /** Una imagen que no se pudo procesar y por que. */
    public record Incidencia(long idImagen, long idAnuncio, String referencia, String motivo) { }

    /** Hubo algo que revisar de la infraestructura: fallos de lectura, de subida o errores inesperados. */
    public boolean hayErrores() {
        return fallosAlSubir > 0 || erroresInfraestructura > 0;
    }

    public String texto() {
        var texto = new StringBuilder();
        texto.append("Modo: ").append(modo)
                .append(" | Revisadas: ").append(revisadas)
                .append(" | Ya tenian miniatura: ").append(yaTenian)
                .append(modo == Modo.PRUEBA ? " | Se crearian: " : " | Creadas: ").append(aCrear)
                .append(" | Original no encontrado: ").append(originalNoEncontrado)
                .append(" | No decodificables: ").append(noDecodificables)
                .append(" | Fallos al subir: ").append(fallosAlSubir)
                .append(" | Duracion: ").append(duracion.toMillis()).append(" ms\n");
        for (var incidencia : incidencias) {
            texto.append(incidencia.idImagen()).append(" | ").append(incidencia.idAnuncio()).append(" | ")
                    .append(incidencia.referencia()).append(" | ").append(incidencia.motivo()).append('\n');
        }
        return texto.toString();
    }
}
