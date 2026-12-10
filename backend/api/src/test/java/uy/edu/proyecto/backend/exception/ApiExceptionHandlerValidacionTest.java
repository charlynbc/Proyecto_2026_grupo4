package uy.edu.proyecto.backend.exception;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;
import org.springframework.core.MethodParameter;
import org.springframework.http.HttpStatus;
import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;

/**
 * El mensaje de una validacion fallida: con un campo invalido dice cual y por
 * que; si el resultado no trae ningun error de campo, el texto generico.
 */
class ApiExceptionHandlerValidacionTest {

    private final ApiExceptionHandler handler = new ApiExceptionHandler();

    private static void metodo(String valor) {
    }

    private MethodArgumentNotValidException conErrores(FieldError... errores)
            throws NoSuchMethodException {
        var resultado = new BeanPropertyBindingResult(new Object(), "solicitud");
        for (FieldError error : errores) {
            resultado.addError(error);
        }
        var parametro = new MethodParameter(
                ApiExceptionHandlerValidacionTest.class.getDeclaredMethod("metodo", String.class), 0);
        return new MethodArgumentNotValidException(parametro, resultado);
    }

    @Test
    void sinErroresDeCampoElMensajeGenericoLlevaTilde() throws Exception {
        var respuesta = handler.validacion(conErrores());

        assertEquals(HttpStatus.BAD_REQUEST, respuesta.getStatusCode());
        assertEquals("VALIDACION_ERROR", respuesta.getBody().code());
        assertEquals("Solicitud inválida", respuesta.getBody().message());
    }

    @Test
    void conUnErrorDeCampoDiceElCampoYElMotivo() throws Exception {
        var respuesta = handler.validacion(conErrores(
                new FieldError("solicitud", "correo", "no puede estar vacío")));

        assertEquals("correo: no puede estar vacío", respuesta.getBody().message());
    }
}
