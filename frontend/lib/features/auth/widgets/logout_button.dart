import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../cuenta/screens/account_routes.dart';
import '../../notificaciones/providers/push_registration_provider.dart';
import '../providers/auth_repository_provider.dart';
import '../repositories/auth_repository.dart';

/// Íconos de la cuenta reusados en el AppBar de cada sección principal:
/// "Mi cuenta", que apila `/cuenta` sobre la pantalla actual, y cerrar
/// sesión, que pide confirmación antes de cerrarla.
///
/// Conserva el nombre `LogoutButton` aunque ahora trae los dos íconos: así
/// no se tocan las 13 pantallas que lo usan como `actions: [LogoutButton()]`.
class LogoutButton extends ConsumerStatefulWidget {
  const LogoutButton({super.key});

  @override
  ConsumerState<LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends ConsumerState<LogoutButton> {
  bool _loggingOut = false;

  Future<void> _confirmAndLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Confirmás que querés cerrar la sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _loggingOut = true);
    try {
      // La baja del token push va antes: después del logout ya no hay sesión
      // para llamar a la API. Nunca falla ni espera más que su timeout corto.
      await ref.read(pushRegistrationControllerProvider).deactivate();
      final repository = await ref.read(authRepositoryProvider.future);
      await repository.logout();
    } on AuthException {
      // Falló el POST, pero igual se vuelve a /login: se limpian la sesión en
      // memoria y, en Android, las cookies guardadas (si ese borrado no
      // falla). En la web la cookie queda en el navegador, y el servidor puede
      // no haberse enterado del cierre, así que allá la sesión sigue válida
      // hasta que venza.
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Con ancho de sobra mide lo de siempre (dos íconos de 48 px). Si el
    // ancho se achica, por ejemplo al redimensionar la ventana en vivo, la
    // fila se reduce en vez de desbordarse. El `Flexible` es lo que le da al
    // `FittedBox` el ancho que queda: el `Row` de las acciones del AppBar
    // les pasa ancho ilimitado a los hijos que no son flexibles. Por eso el
    // botón va siempre en `actions`.
    return Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: const Key('open-account'),
              // `push` y no `go`: la flecha de "Mi cuenta" vuelve a esta pantalla.
              onPressed: () => context.push(kAccountPath),
              tooltip: 'Mi cuenta',
              icon: const Icon(Icons.account_circle_outlined),
            ),
            IconButton(
              onPressed: _loggingOut ? null : _confirmAndLogout,
              tooltip: 'Cerrar sesión',
              icon: _loggingOut
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout),
            ),
          ],
        ),
      ),
    );
  }
}
