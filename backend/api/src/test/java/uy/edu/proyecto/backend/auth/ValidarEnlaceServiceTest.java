package uy.edu.proyecto.backend.auth;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;

import uy.edu.proyecto.backend.exception.ApiException;
import uy.edu.proyecto.backend.parametro.ParametroService;

class ValidarEnlaceServiceTest {

    private final PrimerIngresoRepository primerIngreso = mock(PrimerIngresoRepository.class);
    private final RecuperacionRepository recuperacion = mock(RecuperacionRepository.class);
    private final SesionRepository sesiones = mock(SesionRepository.class);
    private final PasswordEncoder encoder = mock(PasswordEncoder.class);
    private final ApplicationEventPublisher eventos = mock(ApplicationEventPublisher.class);
    private final PrimerIngresoService primerIngresoService =
            new PrimerIngresoService(
                    primerIngreso, encoder, eventos, ParametroService.porDefecto());
    private final RecuperacionService recuperacionService =
            new RecuperacionService(
                    recuperacion, sesiones, encoder, eventos, ParametroService.porDefecto());

    @ParameterizedTest
    @ValueSource(booleans = {true, false})
    void soloConsultaElHashSinConsumirNiPublicarEventos(boolean primero) {
        String token = "token-aleatorio";
        String hash = TokenHash.sha256(token);
        if (primero) {
            when(primerIngreso.buscarContactoDeEnlaceVigente(hash)).thenReturn(Optional.of(
                    new DatosContactoEnlaceResponse("099111222", "098333444", "Av. Italia 1234")));
        } else {
            when(recuperacion.existeEnlaceVigente(hash)).thenReturn(true);
        }

        validar(primero, new ValidarEnlaceRequest(token));

        if (primero) {
            verify(primerIngreso).buscarContactoDeEnlaceVigente(hash);
        } else {
            verify(recuperacion).existeEnlaceVigente(hash);
        }
        verifyNoMoreInteractions(primerIngreso, recuperacion);
        verifyNoInteractions(sesiones, encoder, eventos);
    }

    @ParameterizedTest
    @ValueSource(booleans = {true, false})
    void devuelveElErrorExistenteSiNoEstaVigente(boolean primero) {
        assertEnlaceInvalido(primero, new ValidarEnlaceRequest("inexistente"));
        verifyNoInteractions(sesiones, encoder, eventos);
    }

    @ParameterizedTest
    @ValueSource(booleans = {true, false})
    void tokenAusenteONuloOVacioTieneElMismoErrorSinConsultar(boolean primero) {
        assertEnlaceInvalido(primero, null);
        assertEnlaceInvalido(primero, new ValidarEnlaceRequest(null));
        assertEnlaceInvalido(primero, new ValidarEnlaceRequest(""));
        assertEnlaceInvalido(primero, new ValidarEnlaceRequest("   "));
        verifyNoInteractions(primerIngreso, recuperacion, sesiones, encoder, eventos);
    }

    @Test
    void soloPrimerIngresoDevuelveDatosYRecuperacionSigueSinDevolverNada() throws Exception {
        String hash = TokenHash.sha256("token-aleatorio");
        when(primerIngreso.buscarContactoDeEnlaceVigente(hash)).thenReturn(Optional.of(
                new DatosContactoEnlaceResponse("099111222", null, null)));
        when(recuperacion.existeEnlaceVigente(hash)).thenReturn(true);

        DatosContactoEnlaceResponse datos = primerIngresoService.validarEnlace(
                new ValidarEnlaceRequest("token-aleatorio"));
        recuperacionService.validarEnlace(new ValidarEnlaceRequest("token-aleatorio"));

        assertEquals("099111222", datos.telefono1());
        assertEquals(void.class, RecuperacionService.class
                .getMethod("validarEnlace", ValidarEnlaceRequest.class).getReturnType());
        verify(recuperacion).existeEnlaceVigente(hash);
        verifyNoMoreInteractions(recuperacion);
    }

    private void validar(boolean primero, ValidarEnlaceRequest request) {
        if (primero) {
            primerIngresoService.validarEnlace(request);
        } else {
            recuperacionService.validarEnlace(request);
        }
    }

    private void assertEnlaceInvalido(boolean primero, ValidarEnlaceRequest request) {
        ApiException error = assertThrows(ApiException.class, () -> validar(primero, request));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatus());
        assertEquals("ENLACE_INVALIDO", error.getCode());
        assertEquals("El enlace ya no es válido. Pedí uno nuevo desde la pantalla de ingreso.",
                error.getMessage());
    }
}
