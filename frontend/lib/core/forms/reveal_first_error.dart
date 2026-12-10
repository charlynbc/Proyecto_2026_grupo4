import 'package:flutter/material.dart';

/// Lleva a la vista el primer problema de un formulario que acaba de validarse.
///
/// `Form.validate()` marca los errores pero no mueve el scroll: si el primero
/// quedó fuera de la pantalla, tocar el botón parece no hacer nada. Después de
/// dibujar el próximo cuadro, busca de arriba hacia abajo el primer campo de
/// [form] con error y lo muestra. Si ningún campo tiene error, muestra el
/// primero de [messages] que esté en pantalla: las claves de los mensajes que
/// no son de un campo (contenido, fechas) y que hoy tienen un error, en orden.
void revealFirstError(
  GlobalKey<FormState> form, {
  Iterable<GlobalKey> messages = const [],
}) {
  // Los mensajes se dibujan con el `setState` que sigue a la validación: hay
  // que esperar al cuadro siguiente para que existan y para que los campos
  // ya muestren su error.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final target =
        _firstInvalidField(form.currentContext) ?? _firstBuilt(messages);
    if (target == null || !target.mounted) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.1,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  });
}

BuildContext? _firstBuilt(Iterable<GlobalKey> keys) {
  for (final key in keys) {
    final context = key.currentContext;
    if (context != null) return context;
  }
  return null;
}

/// El primer [FormFieldState] con error, en el orden del árbol (de arriba hacia
/// abajo en una `Column`).
BuildContext? _firstInvalidField(BuildContext? root) {
  if (root == null) return null;
  BuildContext? found;
  void visit(Element element) {
    if (found != null) return;
    if (element is StatefulElement) {
      final state = element.state;
      if (state is FormFieldState && state.hasError) {
        found = element;
        return;
      }
    }
    element.visitChildren(visit);
  }

  (root as Element).visitChildren(visit);
  return found;
}
