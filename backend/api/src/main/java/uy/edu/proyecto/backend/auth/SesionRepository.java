package uy.edu.proyecto.backend.auth;

import java.time.OffsetDateTime;
import java.util.Optional;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class SesionRepository {

    private final JdbcTemplate jdbcTemplate;

    public SesionRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /** Devuelve el id de la sesion creada. */
    public long crear(
            Long idCuenta,
            String tokenHash,
            OffsetDateTime venceEn
    ) {
        return jdbcTemplate.queryForObject(
                """
                INSERT INTO public.sesion
                    (id_cuenta, token_renovacion_hash, vence_en)
                VALUES (?, ?, ?)
                RETURNING id_sesion
                """,
                Long.class,
                idCuenta,
                tokenHash,
                venceEn
        );
    }

    public Optional<SesionRotada> rotar(
            String hashAnterior,
            String hashNuevo,
            OffsetDateTime nuevaExpiracion
    ) {
        return jdbcTemplate.query(
                        """
                        UPDATE public.sesion s
                        SET token_renovacion_hash = ?,
                            vence_en = ?
                        WHERE s.token_renovacion_hash = ?
                          AND s.revocada_en IS NULL
                          AND s.vence_en > CURRENT_TIMESTAMP
                          AND EXISTS (
                              SELECT 1
                              FROM public.cuenta c
                              WHERE c.id_cuenta = s.id_cuenta
                                AND c.habilitada = TRUE
                                AND c.primer_ingreso_completado = TRUE
                                AND (c.ultima_reactivacion_en IS NULL
                                     OR s.creada_en > c.ultima_reactivacion_en)
                          )
                        RETURNING s.id_cuenta, s.id_sesion
                        """,
                        (rs, rowNum) -> new SesionRotada(
                                rs.getLong("id_cuenta"),
                                rs.getLong("id_sesion")
                        ),
                        hashNuevo,
                        nuevaExpiracion,
                        hashAnterior
                )
                .stream()
                .findFirst();
    }

    /**
     * Revoca todas las sesiones vigentes de la cuenta salvo la indicada
     * (null revoca todas). Devuelve cuantas se revocaron.
     */
    public int revocarOtrasSesiones(long idCuenta, String tokenHashActual) {
        if (tokenHashActual == null) {
            return jdbcTemplate.update(
                    """
                    UPDATE public.sesion
                    SET revocada_en = CURRENT_TIMESTAMP
                    WHERE id_cuenta = ?
                      AND revocada_en IS NULL
                    """,
                    idCuenta
            );
        }
        return jdbcTemplate.update(
                """
                UPDATE public.sesion
                SET revocada_en = CURRENT_TIMESTAMP
                WHERE id_cuenta = ?
                  AND revocada_en IS NULL
                  AND token_renovacion_hash <> ?
                """,
                idCuenta,
                tokenHashActual
        );
    }

    public void revocar(String tokenHash) {
        jdbcTemplate.update(
                """
                UPDATE public.sesion
                SET revocada_en = CURRENT_TIMESTAMP
                WHERE token_renovacion_hash = ?
                  AND revocada_en IS NULL
                """,
                tokenHash
        );
    }

    public void revocarPorId(long idSesion, long idCuenta) {
        jdbcTemplate.update(
                """
                UPDATE public.sesion
                SET revocada_en = CURRENT_TIMESTAMP
                WHERE id_sesion = ?
                  AND id_cuenta = ?
                  AND revocada_en IS NULL
                """,
                idSesion,
                idCuenta
        );
    }

    public record SesionRotada(long idCuenta, long idSesion) {
    }
}
