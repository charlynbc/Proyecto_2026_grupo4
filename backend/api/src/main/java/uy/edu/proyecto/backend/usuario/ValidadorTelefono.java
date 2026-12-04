package uy.edu.proyecto.backend.usuario;

import java.util.regex.Pattern;

import com.google.i18n.phonenumbers.NumberParseException;
import com.google.i18n.phonenumbers.PhoneNumberUtil;
import com.google.i18n.phonenumbers.PhoneNumberUtil.PhoneNumberType;
import com.google.i18n.phonenumbers.Phonenumber.PhoneNumber;

/**
 * Regla unica de validez de un telefono, la misma que aplica el formulario
 * (frontend/lib/core/forms/phone_field_rules.dart). La reutilizan las cinco
 * entradas: alta, carga CSV, correccion, datos personales y primer ingreso.
 *
 * <p>Un numero sin "+" se interpreta como uruguayo; uno que empieza con "+" se
 * valida segun su propio pais. Solo se aceptan celulares y lineas fijas (no se
 * exige el prefijo 09): los numeros de servicio (0800, 0900, cortos) y lo que
 * no se puede interpretar se rechazan. El largo maximo (30) lo controla cada
 * servicio con su propio mensaje.
 */
public final class ValidadorTelefono {

    static final String REGION_POR_DEFECTO = "UY";

    /** Lo mismo que deja escribir el formulario: digitos, espacio, + - ( ). */
    private static final Pattern CARACTERES_PERMITIDOS =
            Pattern.compile("[0-9 +\\-()]+");

    private static final PhoneNumberUtil UTIL = PhoneNumberUtil.getInstance();

    private ValidadorTelefono() {
    }

    public static boolean esValido(String telefono) {
        if (telefono == null) {
            return false;
        }
        String texto = telefono.trim();
        if (texto.isEmpty() || !CARACTERES_PERMITIDOS.matcher(texto).matches()) {
            return false;
        }
        try {
            PhoneNumber numero = UTIL.parse(texto, REGION_POR_DEFECTO);
            if (!UTIL.isValidNumber(numero)) {
                return false;
            }
            PhoneNumberType tipo = UTIL.getNumberType(numero);
            return tipo == PhoneNumberType.MOBILE
                    || tipo == PhoneNumberType.FIXED_LINE
                    || tipo == PhoneNumberType.FIXED_LINE_OR_MOBILE;
        } catch (NumberParseException exception) {
            return false;
        }
    }
}
