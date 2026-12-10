package uy.edu.proyecto.backend.usuario;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/**
 * La regla del servidor replica la del formulario
 * (frontend/lib/core/forms/phone_field_rules.dart). Los valores esperados de
 * los dos primeros tests salen de frontend/test/core/forms/
 * phone_field_rules_test.dart: validos en el formulario, validos aca.
 */
class ValidadorTelefonoTest {

    @ParameterizedTest
    @ValueSource(strings = {
        "099 123 456",
        "+598 99 123 456",
        "2123 1234",
        "(02) 123-4567",
        "+34 612345678",
    })
    void aceptaLosTelefonosQueElFormularioAcepta(String telefono) {
        assertTrue(ValidadorTelefono.esValido(telefono), telefono);
    }

    @ParameterizedTest
    @ValueSource(strings = {
        "09912345",
        "(02) 123",
        "+",
        "+5",
        "00",
        "1234567",
        "12345678",
        "00000000",
        "1234567890123456",
        "099123456789",
        "0000",
        "0800 1234",
    })
    void rechazaLosTelefonosQueElFormularioNoAcepta(String telefono) {
        assertFalse(ValidadorTelefono.esValido(telefono), telefono);
    }

    @ParameterizedTest
    @ValueSource(strings = {
        "099111222",
        "098333444",
        "099123456",
        "099555666",
        "099000111",
        "24002233",
        "+598 99 111 222",
    })
    void aceptaLosTelefonosDePruebaDelProyecto(String telefono) {
        assertTrue(ValidadorTelefono.esValido(telefono), telefono);
    }

    @ParameterizedTest
    @ValueSource(strings = {
        "abc",
        "123",
        "0900 1234",
        "911234567",
        "+",
        "",
        "   ",
        "099 111 222 y algo mas",
    })
    void rechazaTextoQueNoEsUnTelefono(String telefono) {
        assertFalse(ValidadorTelefono.esValido(telefono), telefono);
    }

    @ParameterizedTest
    @ValueSource(strings = {"  099111222  ", "\t099111222"})
    void ignoraEspaciosAlrededor(String telefono) {
        assertTrue(ValidadorTelefono.esValido(telefono));
    }

    @Test
    void nuloNoEsValido() {
        assertFalse(ValidadorTelefono.esValido(null));
    }
}
