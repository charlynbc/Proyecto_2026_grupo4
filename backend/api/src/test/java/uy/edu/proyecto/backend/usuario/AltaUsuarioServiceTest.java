package uy.edu.proyecto.backend.usuario;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;

import uy.edu.proyecto.backend.exception.ApiException;

class AltaUsuarioServiceTest {

    private final CuentaRepository repository = mock(CuentaRepository.class);
    // 12:00 UTC del 04/11/2026: en Montevideo es el 04/11/2026.
    private final Clock clock = Clock.fixed(
            Instant.parse("2026-11-04T12:00:00Z"),
            ZoneId.of("America/Montevideo"));
    private final AltaUsuarioService service =
            new AltaUsuarioService(repository, clock);

    @Test
    void creaPersonaYCuentaSocioPendienteSinAsignarContrasena() {
        AltaUsuarioRequest request = request("SOCIO", List.of());
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.crearCuenta(
                "67890127",
                "SOCIO",
                "ana@example.org",
                "099111222",
                null,
                null
        )).thenReturn(12L);

        CuentaCreadaResponse response = service.crear(request);

        assertEquals(12L, response.id());
        assertEquals("SOCIO", response.rol());
        assertEquals("ACTIVA", response.estado());
        assertFalse(response.activada());
        verify(repository).crearPersonaSiNoExiste(
                "67890127",
                "Ana",
                "Perez",
                LocalDate.of(1990, 1, 1)
        );
    }

    @Test
    void normalizaCiCorreoYCamposOpcionales() {
        AltaUsuarioRequest request = new AltaUsuarioRequest(
                "6.789.012-7",
                " Ana ",
                " Perez ",
                LocalDate.of(1990, 1, 1),
                " ANA@Example.org ",
                " 099111222 ",
                " ",
                " ",
                "SOCIO",
                null
        );
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.crearCuenta(
                "67890127",
                "SOCIO",
                "ana@example.org",
                "099111222",
                null,
                null
        )).thenReturn(12L);

        service.crear(request);

        verify(repository).crearCuenta(
                "67890127",
                "SOCIO",
                "ana@example.org",
                "099111222",
                null,
                null
        );
    }

    @Test
    void rechazaCiInvalidaAntesDeConsultarRepositorio() {
        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(new AltaUsuarioRequest(
                        "67890128",
                        "Ana",
                        "Perez",
                        LocalDate.of(1990, 1, 1),
                        "ana@example.org",
                        "099111222",
                        null,
                        null,
                        "SOCIO",
                        List.of()
                ))
        );

        assertEquals("CI_INVALIDA", error.getCode());
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatus());
        verifyNoInteractions(repository);
    }

    @Test
    void rechazaDatosPersonalesQueNoCoinciden() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(new CuentaRepository.PersonaRegistrada(
                        "67890127",
                        "Ana",
                        "Gomez",
                        LocalDate.of(1990, 1, 1)
                )));

        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("SOCIO", List.of()))
        );

        assertEquals("DATOS_PERSONA_DISCORDANTES", error.getCode());
        assertEquals(HttpStatus.CONFLICT, error.getStatus());
    }

    @Test
    void rechazaSocioDuplicado() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.existeCuentaSocio("67890127")).thenReturn(true);

        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("SOCIO", List.of()))
        );

        assertEquals("SOCIO_DUPLICADO", error.getCode());
        assertEquals(HttpStatus.CONFLICT, error.getStatus());
    }

    @Test
    void rechazaEmpleadoPendienteYaHabilitado() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.especialidadesExistentes(List.of(5L))).thenReturn(List.of(5L));
        when(repository.existeCuentaEmpleadoHabilitada("67890127")).thenReturn(true);

        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("MEDICO", List.of(5L)))
        );

        assertEquals("EMPLEADO_DUPLICADO", error.getCode());
    }

    @Test
    void medicoRequiereEspecialidadExistenteYLaAsocia() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.especialidadesExistentes(List.of(5L))).thenReturn(List.of(5L));
        when(repository.crearCuenta(
                "67890127",
                "MEDICO",
                "ana@example.org",
                "099111222",
                null,
                null
        )).thenReturn(13L);

        service.crear(request("MEDICO", List.of(5L)));

        verify(repository).asociarEspecialidades(13L, List.of(5L));
    }

    @Test
    void rechazaMedicoSinEspecialidad() {
        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("MEDICO", List.of()))
        );

        assertEquals("VALIDACION", error.getCode());
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatus());
        verifyNoInteractions(repository);
    }

    @Test
    void rechazaEspecialidadesNoExistentes() {
        when(repository.especialidadesExistentes(List.of(5L))).thenReturn(List.of());

        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("MEDICO", List.of(5L)))
        );

        assertEquals("VALIDACION", error.getCode());
        verify(repository).especialidadesExistentes(List.of(5L));
    }

    @Test
    void convierteCarreraDeUnicidadEnDuplicadoDeCuenta() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.crearCuenta(
                "67890127",
                "SOCIO",
                "ana@example.org",
                "099111222",
                null,
                null
        )).thenThrow(new DuplicateKeyException("unique"));

        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("SOCIO", List.of()))
        );

        assertEquals("SOCIO_DUPLICADO", error.getCode());
    }

    @Test
    void rechazaEspecialidadesEnRolesNoMedicos() {
        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(request("SOCIO", List.of(5L)))
        );

        assertEquals("VALIDACION", error.getCode());
        verifyNoInteractions(repository);
    }

    @ParameterizedTest
    @ValueSource(strings = {"abc", "123", "0800 1234", "911234567"})
    void rechazaTelefono1Invalido(String telefono) {
        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(conTelefonos(telefono, null))
        );

        assertEquals("VALIDACION", error.getCode());
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatus());
        assertEquals("El teléfono no es válido", error.getMessage());
        verifyNoInteractions(repository);
    }

    @ParameterizedTest
    @ValueSource(strings = {"abc", "123", "0800 1234", "911234567"})
    void rechazaTelefono2InvalidoCuandoViene(String telefono) {
        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(conTelefonos("099111222", telefono))
        );

        assertEquals("VALIDACION", error.getCode());
        assertEquals("El teléfono 2 no es válido", error.getMessage());
        verifyNoInteractions(repository);
    }

    @Test
    void aceptaCelularUruguayoEInternacionalConMas() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.crearCuenta(
                "67890127", "SOCIO", "ana@example.org",
                "+34 612345678", "099111222", null
        )).thenReturn(14L);

        CuentaCreadaResponse response = service.crear(
                conTelefonos("+34 612345678", "099111222"));

        assertEquals(14L, response.id());
    }

    @Test
    void telefono2VacioSigueSiendoOpcional() {
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(persona()));
        when(repository.crearCuenta(
                "67890127", "SOCIO", "ana@example.org",
                "099111222", null, null
        )).thenReturn(15L);

        assertEquals(15L, service.crear(conTelefonos("099111222", "  ")).id());
    }

    @ParameterizedTest
    @ValueSource(strings = {"1899-12-31", "2026-11-05", "2030-01-01"})
    void rechazaFechaDeNacimientoFueraDeRango(String fecha) {
        ApiException error = assertThrows(
                ApiException.class,
                () -> service.crear(conFecha(LocalDate.parse(fecha)))
        );

        assertEquals("VALIDACION", error.getCode());
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatus());
        verifyNoInteractions(repository);
    }

    @Test
    void mensajeDeFechaFuturaYAnteriorA1900() {
        ApiException futura = assertThrows(ApiException.class,
                () -> service.crear(conFecha(LocalDate.of(2026, 11, 5))));
        ApiException antigua = assertThrows(ApiException.class,
                () -> service.crear(conFecha(LocalDate.of(1899, 12, 31))));

        assertEquals("La fecha de nacimiento no puede ser futura",
                futura.getMessage());
        assertEquals(
                "La fecha de nacimiento no puede ser anterior al 01/01/1900",
                antigua.getMessage());
    }

    @ParameterizedTest
    @ValueSource(strings = {"1900-01-01", "2026-11-04"})
    void aceptaElPrimeroDeEneroDe1900YHoy(String fecha) {
        LocalDate nacimiento = LocalDate.parse(fecha);
        when(repository.buscarPersonaParaActualizar("67890127"))
                .thenReturn(Optional.of(new CuentaRepository.PersonaRegistrada(
                        "67890127", "Ana", "Perez", nacimiento)));
        when(repository.crearCuenta(
                "67890127", "SOCIO", "ana@example.org",
                "099111222", null, null
        )).thenReturn(16L);

        assertEquals(16L, service.crear(conFecha(nacimiento)).id());
    }

    private AltaUsuarioRequest conTelefonos(String telefono1, String telefono2) {
        return new AltaUsuarioRequest(
                "67890127", "Ana", "Perez", LocalDate.of(1990, 1, 1),
                "ana@example.org", telefono1, telefono2, null,
                "SOCIO", List.of());
    }

    private AltaUsuarioRequest conFecha(LocalDate fecha) {
        return new AltaUsuarioRequest(
                "67890127", "Ana", "Perez", fecha,
                "ana@example.org", "099111222", null, null,
                "SOCIO", List.of());
    }

    private AltaUsuarioRequest request(String rol, List<Long> especialidades) {
        return new AltaUsuarioRequest(
                "67890127",
                "Ana",
                "Perez",
                LocalDate.of(1990, 1, 1),
                "ana@example.org",
                "099111222",
                null,
                null,
                rol,
                especialidades
        );
    }

    private CuentaRepository.PersonaRegistrada persona() {
        return new CuentaRepository.PersonaRegistrada(
                "67890127",
                "Ana",
                "Perez",
                LocalDate.of(1990, 1, 1)
        );
    }
}
