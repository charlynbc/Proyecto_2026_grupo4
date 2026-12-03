package uy.edu.proyecto.backend.estadistica;

import java.util.Locale;

import org.springframework.http.HttpStatus;

import uy.edu.proyecto.backend.exception.ApiException;

/** Desglose opcional de Consultas por estado (parametro {@code agruparPor}). */
enum AgrupacionConsulta {
    ESPECIALIDAD,
    MEDICO,
    CONSULTORIO,
    FECHA;

    /**
     * Interpreta el parametro: ausente, vacio o en blanco es "sin agrupar" (null); se ignoran mayusculas y espacios
     * de los extremos; cualquier otro valor es un 400 VALIDACION.
     */
    static AgrupacionConsulta interpretar(String agruparPor) {
        if (agruparPor == null || agruparPor.isBlank()) {
            return null;
        }
        String valor = agruparPor.trim().toUpperCase(Locale.ROOT);
        for (AgrupacionConsulta agrupacion : values()) {
            if (agrupacion.name().equals(valor)) {
                return agrupacion;
            }
        }
        throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDACION",
                "agruparPor debe ser ESPECIALIDAD, MEDICO, CONSULTORIO o FECHA");
    }
}
