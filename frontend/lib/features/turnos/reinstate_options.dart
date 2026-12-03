import '../especialidades/models/specialty.dart';
import 'models/doctor.dart';

/// Cuál de los dos desplegables de «Rehabilitar fechas» se eligió primero. Ese
/// es el ancla: ofrece todo su catálogo y el otro se filtra por él. Cambiar el
/// ancla manda: si lo ya elegido en el otro no es compatible, se quita.
enum ReinstateAnchor { none, doctor, specialty }

const String kSpecialtyRemovedNotice =
    'Se quitó la especialidad elegida porque ese médico no la atiende.';

const String kDoctorRemovedNotice =
    'Se quitó el médico elegido porque no atiende esa especialidad.';

/// Lo elegido en los dos desplegables y cuál de los dos es el ancla.
class ReinstateSelection {
  const ReinstateSelection({
    this.doctorId,
    this.specialtyId,
    this.anchor = ReinstateAnchor.none,
  });

  final int? doctorId;
  final int? specialtyId;
  final ReinstateAnchor anchor;
}

/// El médico ejerce la especialidad [specialtyId].
bool doctorAttends(Doctor doctor, int specialtyId) =>
    doctor.specialties.any((specialty) => specialty.id == specialtyId);

Doctor? _doctorById(List<Doctor> doctors, int? id) {
  if (id == null) return null;
  for (final doctor in doctors) {
    if (doctor.id == id) return doctor;
  }
  return null;
}

/// Los médicos que ofrece «Médico»: todos, salvo que la especialidad sea el
/// ancla, y entonces solo los que la atienden.
List<Doctor> reinstateDoctorOptions(
  List<Doctor> doctors,
  ReinstateSelection selection,
) {
  final specialtyId = selection.specialtyId;
  if (specialtyId == null || selection.anchor != ReinstateAnchor.specialty) {
    return doctors;
  }
  return [
    for (final doctor in doctors)
      if (doctorAttends(doctor, specialtyId)) doctor,
  ];
}

/// Las especialidades que ofrece «Especialidad»: todas, salvo que el médico
/// sea el ancla, y entonces solo las suyas.
List<Specialty> reinstateSpecialtyOptions(
  List<Specialty> catalog,
  List<Doctor> doctors,
  ReinstateSelection selection,
) {
  final doctor = _doctorById(doctors, selection.doctorId);
  if (doctor == null || selection.anchor != ReinstateAnchor.doctor) {
    return catalog;
  }
  return [
    for (final specialty in catalog)
      if (doctorAttends(doctor, specialty.id)) specialty,
  ];
}

/// Se eligió [id] en «Médico» (`null` es «Elegí»). Si el médico es el ancla y
/// la especialidad elegida no es de ese médico, se quita la especialidad.
({ReinstateSelection selection, String? notice}) chooseDoctor(
  List<Doctor> doctors,
  ReinstateSelection current,
  int? id,
) {
  final specialtyId = current.specialtyId;
  if (id == null) {
    return (
      selection: ReinstateSelection(
        specialtyId: specialtyId,
        anchor: specialtyId == null
            ? ReinstateAnchor.none
            : ReinstateAnchor.specialty,
      ),
      notice: null,
    );
  }
  if (specialtyId == null) {
    return (
      selection: ReinstateSelection(
        doctorId: id,
        anchor: ReinstateAnchor.doctor,
      ),
      notice: null,
    );
  }
  final doctor = _doctorById(doctors, id);
  final incompatible =
      current.anchor == ReinstateAnchor.doctor &&
      doctor != null &&
      !doctorAttends(doctor, specialtyId);
  if (incompatible) {
    return (
      selection: ReinstateSelection(
        doctorId: id,
        anchor: ReinstateAnchor.doctor,
      ),
      notice: kSpecialtyRemovedNotice,
    );
  }
  return (
    selection: ReinstateSelection(
      doctorId: id,
      specialtyId: specialtyId,
      anchor: current.anchor,
    ),
    notice: null,
  );
}

/// Se eligió [id] en «Especialidad» (`null` es «Elegí»). Si la especialidad es
/// el ancla y el médico elegido no la atiende, se quita el médico.
({ReinstateSelection selection, String? notice}) chooseSpecialty(
  List<Doctor> doctors,
  ReinstateSelection current,
  int? id,
) {
  final doctorId = current.doctorId;
  if (id == null) {
    return (
      selection: ReinstateSelection(
        doctorId: doctorId,
        anchor: doctorId == null
            ? ReinstateAnchor.none
            : ReinstateAnchor.doctor,
      ),
      notice: null,
    );
  }
  if (doctorId == null) {
    return (
      selection: ReinstateSelection(
        specialtyId: id,
        anchor: ReinstateAnchor.specialty,
      ),
      notice: null,
    );
  }
  final doctor = _doctorById(doctors, doctorId);
  final incompatible =
      current.anchor == ReinstateAnchor.specialty &&
      doctor != null &&
      !doctorAttends(doctor, id);
  if (incompatible) {
    return (
      selection: ReinstateSelection(
        specialtyId: id,
        anchor: ReinstateAnchor.specialty,
      ),
      notice: kDoctorRemovedNotice,
    );
  }
  return (
    selection: ReinstateSelection(
      doctorId: doctorId,
      specialtyId: id,
      anchor: current.anchor,
    ),
    notice: null,
  );
}
