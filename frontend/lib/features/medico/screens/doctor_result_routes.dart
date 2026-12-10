/// Resultado de una consulta del médico (RF-23): el patrón de ruta, con `:id`.
const String kDoctorResultPath = '/medico/consultas/:id/resultado';

/// La ruta concreta del resultado de la consulta [appointmentId]. El nombre del
/// paciente no va en la dirección (queda en el historial del navegador): quien
/// abre la pantalla lo pasa en `extra`, y sin él el encabezado no lo muestra.
String doctorResultLocation(int appointmentId) =>
    '/medico/consultas/$appointmentId/resultado';
