import 'package:agenda_medica/features/especialidades/models/specialty.dart';
import 'package:agenda_medica/features/especialidades/specialty_sorting.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _names(List<Specialty> items) => [
  for (final item in items) item.name,
];

void main() {
  // El servidor las manda en el orden pedido (nombre o fecha de alta): la
  // función solo resuelve el sentido, no vuelve a ordenar.
  const served = [
    Specialty(id: 2, name: 'Cardiología', requiresReferral: true),
    Specialty(id: 1, name: 'Medicina General', requiresReferral: false),
    Specialty(id: 3, name: 'Ñandú', requiresReferral: false),
  ];

  test('ascendente conserva el orden en que llegaron', () {
    expect(_names(sortSpecialties(served, ascending: true)), [
      'Cardiología',
      'Medicina General',
      'Ñandú',
    ]);
  });

  test('descendente invierte el orden en que llegaron', () {
    expect(_names(sortSpecialties(served, ascending: false)), [
      'Ñandú',
      'Medicina General',
      'Cardiología',
    ]);
  });

  test('no modifica la lista original', () {
    final original = List<Specialty>.of(served);

    sortSpecialties(original, ascending: false);

    expect(_names(original), ['Cardiología', 'Medicina General', 'Ñandú']);
  });

  test('con lista vacía devuelve una lista vacía', () {
    expect(sortSpecialties(const [], ascending: false), isEmpty);
    expect(sortSpecialties(const [], ascending: true), isEmpty);
  });

  test('con un solo elemento da el mismo en los dos sentidos', () {
    const one = [
      Specialty(id: 1, name: 'Medicina General', requiresReferral: false),
    ];

    expect(_names(sortSpecialties(one, ascending: true)), ['Medicina General']);
    expect(_names(sortSpecialties(one, ascending: false)), [
      'Medicina General',
    ]);
  });
}
