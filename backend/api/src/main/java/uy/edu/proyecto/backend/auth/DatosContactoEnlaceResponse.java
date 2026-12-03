package uy.edu.proyecto.backend.auth;

/**
 * Datos de contacto que el administrador cargo para la cuenta, devueltos al
 * validar el enlace de primer ingreso para precargar el formulario.
 * telefono2 y direccion pueden ser null.
 */
public record DatosContactoEnlaceResponse(
        String telefono1,
        String telefono2,
        String direccion
) {
}
