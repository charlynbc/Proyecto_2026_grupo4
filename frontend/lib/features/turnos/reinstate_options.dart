import '../especialidades/models/specialty.dart';
import 'models/doctor.dart';

/// El médico ejerce la especialidad [specialtyId].
bool doctorAttends(Doctor doctor, int specialtyId) =>
    doctor.specialties.any((specialty) => specialty.id == specialtyId);

/// Lo que muestran «Médico» y «Especialidad» de «Rehabilitar fechas»: qué
/// ofrece cada uno, qué tiene elegido (con lo que se seleccionó solo) y cuáles
/// quedan bloqueados.
///
/// Los dos desplegables están siempre filtrados entre sí, así que no se puede
/// armar una combinación que no existe. Cuando a uno le queda una sola opción
/// a partir de lo que hay elegido en el otro, esa opción se selecciona sola y
/// el desplegable se bloquea. Con la pantalla recién abierta no se bloquea
/// nada. La única forma de volver atrás es «Limpiar».
class ReinstateFields {
  const ReinstateFields({
    required this.doctorOptions,
    required this.specialtyOptions,
    required this.doctorId,
    required this.specialtyId,
    required this.doctorLocked,
    required this.specialtyLocked,
  });

  final List<Doctor> doctorOptions;
  final List<Specialty> specialtyOptions;
  final int? doctorId;
  final int? specialtyId;
  final bool doctorLocked;
  final bool specialtyLocked;
}

/// Los médicos que ofrece «Médico»: todos, o solo los que atienden
/// [specialtyId] si hay una elegida.
List<Doctor> reinstateDoctorOptions(List<Doctor> doctors, int? specialtyId) {
  if (specialtyId == null) return doctors;
  return [
    for (final doctor in doctors)
      if (doctorAttends(doctor, specialtyId)) doctor,
  ];
}

/// Las especialidades que ofrece «Especialidad»: las de [doctorId] si hay un
/// médico elegido; si no, solo las que al menos un médico atiende.
List<Specialty> reinstateSpecialtyOptions(
  List<Specialty> catalog,
  List<Doctor> doctors,
  int? doctorId,
) {
  Doctor? chosen;
  for (final doctor in doctors) {
    if (doctor.id == doctorId) chosen = doctor;
  }
  return [
    for (final specialty in catalog)
      if (chosen != null
          ? doctorAttends(chosen, specialty.id)
          : doctors.any((doctor) => doctorAttends(doctor, specialty.id)))
        specialty,
  ];
}

/// Resuelve lo que se ve a partir de lo elegido ([doctorId] y [specialtyId]):
/// descarta lo que ya no existe, selecciona solo la única opción que quede y
/// calcula los bloqueos.
ReinstateFields reinstateFields({
  required List<Specialty> catalog,
  required List<Doctor> doctors,
  int? doctorId,
  int? specialtyId,
}) {
  var doctor = doctors.any((d) => d.id == doctorId) ? doctorId : null;
  var specialty = catalog.any((s) => s.id == specialtyId) ? specialtyId : null;

  // A «Médico» le queda una sola opción por la especialidad elegida.
  final byDoctors = reinstateDoctorOptions(doctors, specialty);
  if (specialty != null && doctor == null && byDoctors.length == 1) {
    doctor = byDoctors.single.id;
  }
  // A «Especialidad» le queda una sola opción por el médico elegido.
  final bySpecialties = reinstateSpecialtyOptions(catalog, doctors, doctor);
  if (doctor != null && specialty == null && bySpecialties.length == 1) {
    specialty = bySpecialties.single.id;
  }

  final doctorOptions = reinstateDoctorOptions(doctors, specialty);
  final specialtyOptions = reinstateSpecialtyOptions(catalog, doctors, doctor);
  return ReinstateFields(
    doctorOptions: doctorOptions,
    specialtyOptions: specialtyOptions,
    doctorId: doctor,
    specialtyId: specialty,
    doctorLocked: specialty != null && doctorOptions.length == 1,
    specialtyLocked: doctor != null && specialtyOptions.length == 1,
  );
}
