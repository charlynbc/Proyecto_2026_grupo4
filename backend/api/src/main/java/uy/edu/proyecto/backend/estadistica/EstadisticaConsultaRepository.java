package uy.edu.proyecto.backend.estadistica;

import java.sql.Date;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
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

    // Desglose: una sola consulta; solo cambian los fragmentos de cada agrupacion (ver Fragmentos), que salen de
    // un switch sobre el enum y nunca del texto del usuario. Los fragmentos se unen con formatted.
    // El orden de los parametros es hoy (dentro del CASE), desde y hasta.
    private static final String SQL_AGRUPADA = """
            WITH efectivas AS (
                SELECT %s AS id,
                       %s AS nombre,
                       %s AS apellido,
                       %s AS ubicacion,
                       %s AS fecha,
                       %s AS estado
                FROM public.consulta c
                JOIN public.numero n ON n.id_numero = c.id_numero
                JOIN public.turno t ON t.id_turno = n.id_turno
                JOIN public.turno_semanal ts ON ts.id_turno_semanal = t.id_turno_semanal
                %s
                WHERE t.fecha >= ?
                  AND t.fecha <= ?
            )
            SELECT id, nombre, apellido, ubicacion, fecha,
                   COUNT(*) FILTER (WHERE estado = 'AGENDADA') AS agendada,
                   COUNT(*) FILTER (WHERE estado = 'ATENDIDA') AS atendida,
                   COUNT(*) FILTER (WHERE estado = 'CANCELADA_SOCIO') AS cancelada_socio,
                   COUNT(*) FILTER (WHERE estado = 'CANCELADA_INSTITUCION') AS cancelada_institucion,
                   COUNT(*) FILTER (WHERE estado = 'NO_ASISTIO') AS no_asistio,
                   COUNT(*) FILTER (WHERE estado = 'NO_ATENDIDA') AS no_atendida,
                   COUNT(*) FILTER (WHERE estado = 'NO_SE_PRESENTO') AS no_se_presento,
                   COUNT(*) AS total
            FROM efectivas
            GROUP BY id, nombre, apellido, ubicacion, fecha
            ORDER BY %s
            """;

    private static final String ORDEN_POR_TOTAL = "total DESC, nombre ASC, apellido ASC NULLS LAST, id ASC";

    /** Los pedazos de SQL que cambian segun la agrupacion. */
    private record Fragmentos(String id, String nombre, String apellido, String ubicacion, String fecha,
            String joins, String orden) {

        static Fragmentos de(AgrupacionConsulta agrupacion) {
            return switch (agrupacion) {
                case ESPECIALIDAD -> new Fragmentos(
                        "ts.id_especialidad", "e.nombre", "NULL::text", "NULL::text", "NULL::date",
                        "JOIN public.especialidad e ON e.id_especialidad = ts.id_especialidad",
                        ORDEN_POR_TOTAL);
                case MEDICO -> new Fragmentos(
                        "ts.id_medico", "p.nombre", "p.apellido", "NULL::text", "NULL::date",
                        "JOIN public.cuenta m ON m.id_cuenta = ts.id_medico "
                                + "JOIN public.persona p ON p.ci = m.ci",
                        ORDEN_POR_TOTAL);
                case CONSULTORIO -> new Fragmentos(
                        "t.id_consultorio", "co.nombre", "NULL::text", "co.ubicacion", "NULL::date",
                        "JOIN public.consultorio co ON co.id_consultorio = t.id_consultorio",
                        ORDEN_POR_TOTAL);
                // Sin tope: a lo sumo una fila por dia calendario con consultas dentro del periodo.
                case FECHA -> new Fragmentos(
                        "NULL::bigint", "NULL::text", "NULL::text", "NULL::text", "t.fecha",
                        "",
                        "fecha ASC");
            };
        }
    }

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

    /** Los grupos con al menos una consulta, con los siete estados efectivos de cada uno. */
    public List<EstadisticaConsultaResponse.Item> contarPorGrupo(
            LocalDate desde, LocalDate hasta, LocalDate hoy, AgrupacionConsulta agrupacion) {
        Fragmentos f = Fragmentos.de(agrupacion);
        String sql = SQL_AGRUPADA.formatted(
                f.id(), f.nombre(), f.apellido(), f.ubicacion(), f.fecha(),
                EstadoEfectivoSql.CASE_ESTADO_EFECTIVO, f.joins(), f.orden());
        return jdbcTemplate.query(
                sql,
                (rs, fila) -> {
                    long id = rs.getLong("id");
                    Long idONull = rs.wasNull() ? null : id;
                    Date fecha = rs.getDate("fecha");
                    Map<String, Long> estados = new LinkedHashMap<>();
                    for (String estado : EstadisticaConsultaService.ESTADOS) {
                        estados.put(estado, rs.getLong(estado.toLowerCase(Locale.ROOT)));
                    }
                    return new EstadisticaConsultaResponse.Item(
                            idONull,
                            rs.getString("nombre"),
                            rs.getString("apellido"),
                            rs.getString("ubicacion"),
                            fecha == null ? null : fecha.toLocalDate(),
                            estados,
                            rs.getLong("total"));
                },
                Date.valueOf(hoy),
                Date.valueOf(desde),
                Date.valueOf(hasta)
        );
    }
}
