package uy.edu.proyecto.backend.estadistica;

import java.sql.Date;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.Map;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class EstadisticaConsultaRepository {

    // Periodo sobre la fecha de la consulta medica (turno.fecha), no sobre agendada_en.
    // Estado efectivo: mismas reglas que ConsultaRepository y AgendaConsultaRepository. Una consulta
    // AGENDADA sin resultado cuyo dia ya termino (turno.fecha < hoy) es NO_ATENDIDA si el socio tiene aviso
    // de llegada ese dia y NO_ASISTIO si no. Nada se persiste. Cada fila de consulta se une por clave
    // primaria con un unico numero y turno, y el aviso se consulta con EXISTS: no hay duplicados.
    // El CASE esta en EstadoEfectivoSql y se une con formatted (nunca con "+" pegado a un bloque de texto).
    private static final String SQL = """
            SELECT %s AS estado_efectivo,
                   COUNT(*) AS cantidad
            FROM public.consulta c
            JOIN public.numero n ON n.id_numero = c.id_numero
            JOIN public.turno t ON t.id_turno = n.id_turno
            WHERE t.fecha >= ?
              AND t.fecha <= ?
            GROUP BY 1
            """.formatted(EstadoEfectivoSql.CASE_ESTADO_EFECTIVO);

    private final JdbcTemplate jdbcTemplate;

    public EstadisticaConsultaRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /** Cantidad por estado efectivo; los estados sin consultas no figuran en el mapa. */
    public Map<String, Long> contarPorEstado(LocalDate desde, LocalDate hasta, LocalDate hoy) {
        Map<String, Long> cantidades = new HashMap<>();
        jdbcTemplate.query(
                SQL,
                rs -> {
                    cantidades.put(rs.getString("estado_efectivo"), rs.getLong("cantidad"));
                },
                Date.valueOf(hoy),
                Date.valueOf(desde),
                Date.valueOf(hasta)
        );
        return cantidades;
    }
}
