const String kDoctorPatientHistoryPath = '/medico/pacientes/:socioId/historia';

/// La ruta de la historia del paciente [socioId]. El nombre del paciente no va
/// en la dirección: quien abre la pantalla lo pasa en `extra`.
String doctorPatientHistoryLocation(int socioId) =>
    '/medico/pacientes/$socioId/historia';
