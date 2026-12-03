import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:agenda_medica/features/turnos/models/doctor.dart';
import 'package:agenda_medica/features/turnos/doctor_specialty_fields.dart';
import 'package:flutter_test/flutter_test.dart';

const _general = Specialty(
  id: 1,
  name: 'Medicina General',
  requiresReferral: false,
);
const _cardio = Specialty(id: 2, name: 'Cardiología', requiresReferral: true);
const _derma = Specialty(id: 3, name: 'Dermatología', requiresReferral: true);

/// Ningún médico la atiende.
const _trauma = Specialty(id: 4, name: 'Traumatología', requiresReferral: true);

const _catalog = [_cardio, _derma, _general, _trauma];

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

DoctorSpecialtyFields _fields({int? doctorId, int? specialtyId}) =>
    doctorSpecialtyFields(
      catalog: _catalog,
      doctors: _doctors,
      doctorId: doctorId,
      specialtyId: specialtyId,
    );

List<int> _doctorIds(DoctorSpecialtyFields f) => [
  for (final d in f.doctorOptions) d.id,
];

List<int> _specialtyIds(DoctorSpecialtyFields f) => [
  for (final s in f.specialtyOptions) s.id,
];

void main() {
  group('sin selección', () {
    test('Médico ofrece todos y Especialidad solo las que algún médico '
        'atiende', () {
      final f = _fields();

      expect(_doctorIds(f), [12, 10, 11]);
      expect(_specialtyIds(f), [2, 3, 1]);
      expect(f.doctorId, isNull);
      expect(f.specialtyId, isNull);
      expect(f.doctorLocked, isFalse);
      expect(f.specialtyLocked, isFalse);
    });

    test('con un solo médico y una sola especialidad no se bloquea nada', () {
      final f = doctorSpecialtyFields(
        catalog: const [_general],
        doctors: const [_carla],
      );

      expect(_doctorIds(f), [10]);
      expect(f.doctorId, isNull);
      expect(f.specialtyId, isNull);
      expect(f.doctorLocked, isFalse);
      expect(f.specialtyLocked, isFalse);
    });

    test('una especialidad que ningún médico atiende no se ofrece', () {
      expect(_specialtyIds(_fields()), isNot(contains(4)));
    });
  });

  group('elegir primero el médico', () {
    test('Florencia Acosta: Especialidad ofrece solo las suyas y no se '
        'selecciona nada solo', () {
      final f = _fields(doctorId: 12);

      expect(_specialtyIds(f), [3, 1]);
      expect(f.doctorId, 12);
      expect(f.specialtyId, isNull);
      expect(f.specialtyLocked, isFalse);
      expect(f.doctorLocked, isFalse);
    });

    test('Carla Méndez, con una sola especialidad: Medicina General se '
        'selecciona sola y Especialidad se bloquea', () {
      final f = _fields(doctorId: 10);

      expect(f.specialtyId, 1);
      expect(f.specialtyLocked, isTrue);
      expect(_specialtyIds(f), [1]);
      // Médico sigue libre: Medicina General la atiende también Florencia.
      expect(_doctorIds(f), [12, 10]);
      expect(f.doctorLocked, isFalse);
    });
  });

  group('elegir primero la especialidad', () {
    test('Medicina General: Médico ofrece solo Florencia Acosta y Carla '
        'Méndez, sin auto-selección', () {
      final f = _fields(specialtyId: 1);

      expect(_doctorIds(f), [12, 10]);
      expect(f.doctorId, isNull);
      expect(f.doctorLocked, isFalse);
      expect(_specialtyIds(f), [2, 3, 1]);
    });

    test('Cardiología, que atiende un solo médico: Esteban Silva se '
        'selecciona solo y Médico se bloquea', () {
      final f = _fields(specialtyId: 2);

      expect(f.doctorId, 11);
      expect(f.doctorLocked, isTrue);
      expect(_doctorIds(f), [11]);
    });
  });

  group('cambiar una elección ya filtrada deja todo válido', () {
    test('Florencia Acosta con Dermatología: Médico queda bloqueado porque '
        'solo ella la atiende', () {
      final f = _fields(doctorId: 12, specialtyId: 3);

      expect(f.doctorId, 12);
      expect(f.specialtyId, 3);
      expect(f.doctorLocked, isTrue);
      expect(f.specialtyLocked, isFalse);
    });

    test('de Dermatología a Medicina General sigue siendo válido y el '
        'médico se conserva', () {
      final f = _fields(doctorId: 12, specialtyId: 1);

      expect(f.doctorId, 12);
      expect(f.specialtyId, 1);
      expect(_doctorIds(f), [12, 10]);
      expect(_specialtyIds(f), [3, 1]);
      expect(f.doctorLocked, isFalse);
      expect(f.specialtyLocked, isFalse);
    });

    test('toda combinación que ofrecen las listas es una combinación real', () {
      for (final doctor in _doctors) {
        for (final specialty in _fields(doctorId: doctor.id).specialtyOptions) {
          final f = _fields(doctorId: doctor.id, specialtyId: specialty.id);
          expect(doctorAttends(doctor, specialty.id), isTrue);
          expect(_doctorIds(f), contains(doctor.id));
          expect(_specialtyIds(f), contains(specialty.id));
        }
      }
    });
  });

  group('valores que ya no existen', () {
    test('un médico o una especialidad desconocidos se ignoran', () {
      final f = _fields(doctorId: 99, specialtyId: 98);

      expect(f.doctorId, isNull);
      expect(f.specialtyId, isNull);
      expect(_doctorIds(f), [12, 10, 11]);
    });
  });

  group('catalogFromDoctors', () {
    List<int> ids(List<Doctor> doctors) => [
      for (final s in catalogFromDoctors(doctors)) s.id,
    ];

    test('sin médicos no hay especialidades', () {
      expect(catalogFromDoctors(const []), isEmpty);
    });

    test('un médico con varias especialidades las aporta todas', () {
      // Dermatología (3) antes que Medicina General (1) por el nombre.
      expect(ids([_florencia]), [3, 1]);
    });

    test('las repetidas entre médicos aparecen una sola vez', () {
      expect(ids([_florencia, _carla]), [3, 1]);
    });

    test('se ordenan por nombre sin distinguir mayúsculas', () {
      const minus = Specialty(id: 7, name: 'alergia', requiresReferral: false);
      const doctor = Doctor(
        id: 20,
        firstName: 'Ana',
        lastName: 'Rey',
        specialties: [_general, minus, _cardio],
      );

      // alergia, Cardiología, Medicina General
      expect(ids([doctor]), [7, 2, 1]);
    });

    test('una especialidad que ningún médico atiende no aparece', () {
      expect(ids([_florencia, _carla, _esteban]), isNot(contains(4)));
      expect(ids([_florencia, _carla, _esteban]), [2, 3, 1]);
    });
  });

  test('doctorAttends mira las especialidades del médico', () {
    expect(doctorAttends(_florencia, 3), isTrue);
    expect(doctorAttends(_florencia, 2), isFalse);
    expect(doctorAttends(_carla, 1), isTrue);
  });
}
