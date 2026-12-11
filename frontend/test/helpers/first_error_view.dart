import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Alto lógico de la ventana de test.
double viewHeight(WidgetTester tester) =>
    tester.view.physicalSize.height / tester.view.devicePixelRatio;

/// La posición del scroll principal de la pantalla: el primer `Scrollable`
/// del árbol, que es el de `CenteredContent` (los de los campos de texto
/// están adentro).
double mainScrollOffset(WidgetTester tester) => tester
    .state<ScrollableState>(find.byType(Scrollable).first)
    .position
    .pixels;

/// [finder] quedó entero por encima de [top] (la barra superior): no se ve.
void expectAboveView(
  WidgetTester tester,
  Finder finder, {
  double top = kToolbarHeight,
}) {
  expect(
    tester.getRect(finder).bottom,
    lessThanOrEqualTo(top),
    reason: 'el campo tenía que quedar arriba, fuera de la vista',
  );
}

/// [finder] se ve entero entre [top] y el borde inferior de la ventana.
void expectInView(
  WidgetTester tester,
  Finder finder, {
  double top = kToolbarHeight,
}) {
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(top), reason: 'quedó arriba');
  expect(rect.bottom, lessThanOrEqualTo(viewHeight(tester)), reason: 'abajo');
}
