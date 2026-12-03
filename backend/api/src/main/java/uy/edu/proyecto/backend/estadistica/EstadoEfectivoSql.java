package uy.edu.proyecto.backend.estadistica;

/**
 * El estado efectivo de una consulta (RF-41), en un solo lugar para las consultas de Consultas por estado.
 *
 * <p>Una consulta AGENDADA sin resultado cuyo dia ya termino ({@code t.fecha < ?}, con {@code ?} igual a hoy) es
 * NO_ATENDIDA si el socio tiene aviso de llegada ese dia y NO_ASISTIO si no. Cualquier otro estado queda como esta.
 * Nada se persiste. El aviso se consulta con EXISTS: no multiplica filas.</p>
 *
 * <p>Usa los alias {@code c} (consulta) y {@code t} (turno) y un unico {@code ?} para hoy. Se inserta en una
 * consulta con {@code formatted}, nunca con {@code +} pegado a un bloque de texto: un bloque descarta los espacios
 * al final de cada linea y pegaria las palabras clave.</p>
 */
final class EstadoEfectivoSql {

    static final String CASE_ESTADO_EFECTIVO = """
            CASE
                WHEN c.estado = 'AGENDADA'
                     AND c.fecha_resultado IS NULL
                     AND t.fecha < ? THEN
                    CASE
                        WHEN EXISTS (
                            SELECT 1
                            FROM public.aviso_llegada a
                            WHERE a.id_socio = c.id_socio
                              AND a.fecha = t.fecha
                        ) THEN 'NO_ATENDIDA'
                        ELSE 'NO_ASISTIO'
                    END
                ELSE c.estado
            END""";

    private EstadoEfectivoSql() {
    }
}
