package uy.edu.proyecto.backend.estadistica;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * Consultas del periodo por estado efectivo. {@code porcentajeCancelacion} es null cuando el total es cero;
 * {@code porcentajeCancelacionTexto} es la representacion para mostrar ("Sin datos" o "12.5 %").
 *
 * <p>{@code agruparPor} e {@code items} solo aparecen cuando se pidio un desglose; sin el, la respuesta es la de
 * siempre. Cada item lleva los siete estados y su total; los campos que no aplican a la agrupacion van en null.</p>
 */
public record EstadisticaConsultaResponse(
        LocalDate desde,
        LocalDate hasta,
        Map<String, Long> estados,
        long totalConsultas,
        long canceladasPorSocio,
        BigDecimal porcentajeCancelacion,
        String porcentajeCancelacionTexto,
        @JsonInclude(JsonInclude.Include.NON_NULL) String agruparPor,
        @JsonInclude(JsonInclude.Include.NON_NULL) List<Item> items
) {

    /** La respuesta sin desglose. */
    public EstadisticaConsultaResponse(
            LocalDate desde,
            LocalDate hasta,
            Map<String, Long> estados,
            long totalConsultas,
            long canceladasPorSocio,
            BigDecimal porcentajeCancelacion,
            String porcentajeCancelacionTexto
    ) {
        this(desde, hasta, estados, totalConsultas, canceladasPorSocio, porcentajeCancelacion,
                porcentajeCancelacionTexto, null, null);
    }

    /** La misma respuesta con el desglose pedido. */
    EstadisticaConsultaResponse conDesglose(String agrupacion, List<Item> filas) {
        return new EstadisticaConsultaResponse(desde, hasta, estados, totalConsultas, canceladasPorSocio,
                porcentajeCancelacion, porcentajeCancelacionTexto, agrupacion, filas);
    }

    /**
     * Un grupo: {@code id} y {@code nombre} segun la agrupacion; {@code apellido} solo para MEDICO,
     * {@code ubicacion} solo para CONSULTORIO y {@code fecha} solo para FECHA. Los demas van en null.
     */
    public record Item(
            Long id,
            String nombre,
            String apellido,
            String ubicacion,
            LocalDate fecha,
            Map<String, Long> estados,
            long total
    ) {
    }
}
