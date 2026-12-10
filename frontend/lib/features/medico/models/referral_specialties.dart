import '../../especialidades/models/specialty.dart';

/// Las especialidades a las que el médico puede emitir un pase: solo las que
/// lo exigen para agendar (`requiresReferral`).
List<Specialty> referralSpecialties(List<Specialty> all) => [
  for (final specialty in all)
    if (specialty.requiresReferral) specialty,
];
