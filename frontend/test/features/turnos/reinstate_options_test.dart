import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:agenda_medica/features/turnos/models/doctor.dart';
import 'package:agenda_medica/features/turnos/reinstate_options.dart';
import 'package:flutter_test/flutter_test.dart';

const _general = Specialty(
  id: 1,
  name: 'Medicina General',
  requiresReferral: false,
);
const _cardio = Specialty(id: 2, name: 'Cardiología', requiresReferral: true);
const _derma = Specialty(id: 3, name: 'Dermatología', requiresReferral: true);

const _catalog = [_cardio, _derma, _general];

const _carla = Doctor(
  id: 10,
  firstName: 'Carla',
  lastName: 'Méndez',
  specialties: [_general],
);
const _esteban = Doctor(
  id: 11,
  firstName: 'Esteban',
  lastName: 'Silva',
  specialties: [_cardio],
);
const _florencia = Doctor(
  id: 12,
  firstName: 'Florencia',
  lastName: 'Acosta',
  specialties: [_general, _derma],
);

const _doctors = [_florencia, _carla, _esteban];

List<int> _doctorIds(ReinstateSelection s) => [
  for (final doctor in reinstateDoctorOptions(_doctors, s)) doctor.id,
];

List<int> _specialtyIds(ReinstateSelection s) => [
  for (final specialty in reinstateSpecialtyOptions(_catalog, _doctors, s))
    specialty.id,
];

void main() {
  group('lo que ofrece cada desplegable', () {
    test('sin ninguna selección ofrece todo el catálogo', () {
      const s = ReinstateSelection();

      expect(_doctorIds(s), [12, 10, 11]);
      expect(_specialtyIds(s), [2, 3, 1]);
    });

    test('con el médico elegido primero, la especialidad ofrece solo las '
        'suyas y los médicos siguen completos', () {
      const s = ReinstateSelection(
        doctorId: 12,
        anchor: ReinstateAnchor.doctor,
      );

      expect(_specialtyIds(s), [3, 1]);
      expect(_doctorIds(s), [12, 10, 11]);
    });

    test('con la especialidad elegida primero, el médico ofrece solo los que '
        'la atienden y las especialidades siguen completas', () {
      const s = ReinstateSelection(
        specialtyId: 1,
        anchor: ReinstateAnchor.specialty,
      );

      expect(_doctorIds(s), [12, 10]);
      expect(_specialtyIds(s), [2, 3, 1]);
    });

    test('con médico y especialidad, el que se eligió segundo queda filtrado '
        'por el primero', () {
      const doctorFirst = ReinstateSelection(
        doctorId: 10,
        specialtyId: 1,
        anchor: ReinstateAnchor.doctor,
      );
      const specialtyFirst = ReinstateSelection(
        doctorId: 10,
        specialtyId: 1,
        anchor: ReinstateAnchor.specialty,
      );

      expect(_specialtyIds(doctorFirst), [1]);
      expect(_doctorIds(doctorFirst), [12, 10, 11]);
      expect(_doctorIds(specialtyFirst), [12, 10]);
      expect(_specialtyIds(specialtyFirst), [2, 3, 1]);
    });

    test('un médico sin especialidades no ofrece ninguna', () {
      const none = Doctor(
        id: 13,
        firstName: 'Sin',
        lastName: 'Especialidad',
        specialties: [],
      );
      const s = ReinstateSelection(
        doctorId: 13,
        anchor: ReinstateAnchor.doctor,
      );

      expect(reinstateSpecialtyOptions(_catalog, const [none], s), isEmpty);
    });

    test('doctorAttends mira las especialidades del médico', () {
      expect(doctorAttends(_florencia, 3), isTrue);
      expect(doctorAttends(_florencia, 2), isFalse);
      expect(doctorAttends(_carla, 1), isTrue);
    });
  });

  group('elegir un médico', () {
    test(
      'sin especialidad elegida solo guarda el médico y lo toma de ancla',
      () {
        final result = chooseDoctor(_doctors, const ReinstateSelection(), 10);

        expect(result.selection.doctorId, 10);
        expect(result.selection.specialtyId, isNull);
        expect(result.selection.anchor, ReinstateAnchor.doctor);
        expect(result.notice, isNull);
      },
    );

    test('si la especialidad elegida es de ese médico, no se quita nada', () {
      const before = ReinstateSelection(
        doctorId: 12,
        specialtyId: 1,
        anchor: ReinstateAnchor.doctor,
      );

      final result = chooseDoctor(_doctors, before, 10);

      expect(result.selection.doctorId, 10);
      expect(result.selection.specialtyId, 1);
      expect(result.notice, isNull);
    });

    test('si la especialidad elegida no es de ese médico, se quita solo la '
        'especialidad y se avisa', () {
      const before = ReinstateSelection(
        doctorId: 10,
        specialtyId: 1,
        anchor: ReinstateAnchor.doctor,
      );

      final result = chooseDoctor(_doctors, before, 11);

      expect(result.selection.doctorId, 11);
      expect(result.selection.specialtyId, isNull);
      expect(result.selection.anchor, ReinstateAnchor.doctor);
      expect(
        result.notice,
        'Se quitó la especialidad elegida porque ese médico no la atiende.',
      );
    });

    test('volver a «Elegí» quita el médico sin avisar y la especialidad pasa '
        'a ser el ancla', () {
      const before = ReinstateSelection(
        doctorId: 10,
        specialtyId: 1,
        anchor: ReinstateAnchor.doctor,
      );

      final result = chooseDoctor(_doctors, before, null);

      expect(result.selection.doctorId, isNull);
      expect(result.selection.specialtyId, 1);
      expect(result.selection.anchor, ReinstateAnchor.specialty);
      expect(result.notice, isNull);
    });

    test('un médico que no está en la lista no quita la especialidad', () {
      const before = ReinstateSelection(
        specialtyId: 1,
        anchor: ReinstateAnchor.specialty,
      );

      final result = chooseDoctor(_doctors, before, 99);

      expect(result.selection.specialtyId, 1);
      expect(result.notice, isNull);
    });
  });

  group('elegir una especialidad', () {
    test(
      'sin médico elegido solo guarda la especialidad y la toma de ancla',
      () {
        final result = chooseSpecialty(_doctors, const ReinstateSelection(), 2);

        expect(result.selection.specialtyId, 2);
        expect(result.selection.doctorId, isNull);
        expect(result.selection.anchor, ReinstateAnchor.specialty);
        expect(result.notice, isNull);
      },
    );

    test('si el médico elegido atiende esa especialidad, no se quita nada', () {
      const before = ReinstateSelection(
        doctorId: 12,
        specialtyId: 1,
        anchor: ReinstateAnchor.specialty,
      );

      final result = chooseSpecialty(_doctors, before, 3);

      expect(result.selection.doctorId, 12);
      expect(result.selection.specialtyId, 3);
      expect(result.notice, isNull);
    });

    test('si el médico elegido no atiende esa especialidad, se quita solo el '
        'médico y se avisa', () {
      const before = ReinstateSelection(
        doctorId: 11,
        specialtyId: 2,
        anchor: ReinstateAnchor.specialty,
      );

      final result = chooseSpecialty(_doctors, before, 1);

      expect(result.selection.specialtyId, 1);
      expect(result.selection.doctorId, isNull);
      expect(result.selection.anchor, ReinstateAnchor.specialty);
      expect(
        result.notice,
        'Se quitó el médico elegido porque no atiende esa especialidad.',
      );
    });

    test('volver a «Elegí» quita la especialidad sin avisar y el médico pasa '
        'a ser el ancla', () {
      const before = ReinstateSelection(
        doctorId: 10,
        specialtyId: 1,
        anchor: ReinstateAnchor.specialty,
      );

      final result = chooseSpecialty(_doctors, before, null);

      expect(result.selection.specialtyId, isNull);
      expect(result.selection.doctorId, 10);
      expect(result.selection.anchor, ReinstateAnchor.doctor);
      expect(result.notice, isNull);
    });

    test('con el ancla en el médico, elegir otra especialidad compatible no '
        'cambia el ancla', () {
      const before = ReinstateSelection(
        doctorId: 12,
        specialtyId: 1,
        anchor: ReinstateAnchor.doctor,
      );

      final result = chooseSpecialty(_doctors, before, 3);

      expect(result.selection.anchor, ReinstateAnchor.doctor);
      expect(result.selection.doctorId, 12);
      expect(result.selection.specialtyId, 3);
    });
  });
}
