package uy.edu.proyecto.backend.auth;

import java.time.OffsetDateTime;
import java.util.Optional;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class CuentaAuthRepository {

    private final JdbcTemplate jdbcTemplate;

    public CuentaAuthRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public Optional<CuentaAutenticacion> buscarParaLogin(
            String ci,
            String acceso
    ) {
        return jdbcTemplate.query(
                        """
                        SELECT
                            c.id_cuenta,
                            p.nombre,
                            p.apellido,
                            c.contrasena_hash,
                            c.rol
                        FROM public.cuenta c
                        JOIN public.persona p ON p.ci = c.ci
                        WHERE c.ci = ?
                          AND c.habilitada = TRUE
                          AND c.primer_ingreso_completado = TRUE
                          AND c.contrasena_hash IS NOT NULL
                          AND (
                              (? = 'SOCIO' AND c.rol = 'SOCIO')
                              OR (
                                  ? = 'EMPLEADO'
                                  AND c.rol IN ('FUNCIONARIO', 'MEDICO', 'ADMINISTRADOR')
                              )
                          )
                        """,
                        (rs, rowNum) -> new CuentaAutenticacion(
                                rs.getLong("id_cuenta"),
                                rs.getString("nombre"),
                                rs.getString("apellido"),
                                rs.getString("contrasena_hash"),
                                rs.getString("rol")
                        ),
                        ci,
                        acceso,
                        acceso
                )
                .stream()
                .findFirst();
    }

    public Optional<CuentaAutenticacion> buscarHabilitadaPorId(Long idCuenta) {
        return jdbcTemplate.query(
                        """
                        SELECT
                            c.id_cuenta,
                            p.nombre,
                            p.apellido,
                            c.contrasena_hash,
                            c.rol
                        FROM public.cuenta c
                        JOIN public.persona p ON p.ci = c.ci
                        WHERE c.id_cuenta = ?
                          AND c.habilitada = TRUE
                          AND c.primer_ingreso_completado = TRUE
                          AND c.contrasena_hash IS NOT NULL
                        """,
                        (rs, rowNum) -> new CuentaAutenticacion(
                                rs.getLong("id_cuenta"),
                                rs.getString("nombre"),
                                rs.getString("apellido"),
                                rs.getString("contrasena_hash"),
                                rs.getString("rol")
                        ),
                        idCuenta
                )
                .stream()
                .findFirst();
    }

    /**
     * Bloquea la fila de la cuenta (FOR UPDATE) y devuelve su hash actual.
     * Solo cuentas habilitadas y con primer ingreso completado.
     */
    public Optional<String> bloquearCredencial(long idCuenta) {
        return jdbcTemplate.query(
                        """
                        SELECT contrasena_hash
                        FROM public.cuenta
                        WHERE id_cuenta = ?
                          AND habilitada = TRUE
                          AND primer_ingreso_completado = TRUE
                          AND contrasena_hash IS NOT NULL
                        FOR UPDATE
                        """,
                        (rs, rowNum) -> rs.getString("contrasena_hash"),
                        idCuenta
                )
                .stream()
                .findFirst();
    }

    public void actualizarContrasena(long idCuenta, String nuevoHash) {
        jdbcTemplate.update(
                """
                UPDATE public.cuenta
                SET contrasena_hash = ?
                WHERE id_cuenta = ?
                """,
                nuevoHash,
                idCuenta
        );
    }

    public Optional<Vigencia> buscarVigencia(long idCuenta, long idSesion) {
        return jdbcTemplate.query(
                        """
                        SELECT c.rol,
                               c.habilitada,
                               c.primer_ingreso_completado,
                               c.ultima_reactivacion_en AS reactivada_en,
                               s.id_sesion IS NOT NULL
                                   AND s.revocada_en IS NULL AS sesion_vigente
                        FROM public.cuenta c
                        LEFT JOIN public.sesion s
                               ON s.id_sesion = ?
                              AND s.id_cuenta = c.id_cuenta
                        WHERE c.id_cuenta = ?
                        """,
                        (rs, rowNum) -> new Vigencia(
                                rs.getString("rol"),
                                rs.getBoolean("habilitada"),
                                rs.getBoolean("primer_ingreso_completado"),
                                rs.getObject("reactivada_en", OffsetDateTime.class),
                                rs.getBoolean("sesion_vigente")
                        ),
                        idSesion,
                        idCuenta
                )
                .stream()
                .findFirst();
    }

    public record Vigencia(
            String rol,
            boolean habilitada,
            boolean primerIngresoCompletado,
            OffsetDateTime reactivadaEn,
            boolean sesionVigente
    ) {
    }

    public record CuentaAutenticacion(
            Long id,
            String nombre,
            String apellido,
            String passwordHash,
            String rol
    ) {
    }
}
