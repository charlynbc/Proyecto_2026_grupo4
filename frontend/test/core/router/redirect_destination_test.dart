import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:flutter_test/flutter_test.dart';

/// El guardián conserva la pantalla pedida mientras se verifica la sesión
/// (F5 o una dirección pegada en la web) en `/?destino=...` y la restaura al
/// terminar la verificación, siempre pasando por el mismo guardián.
void main() {
  const checking = SessionState(status: SessionStatus.checking);
  const anonymous = SessionState();

  SessionState signedIn(UserRole role) => SessionState(
    status: SessionStatus.authenticated,
    accessToken: 't',
    role: role,
  );

  String? at(SessionState session, String location) =>
      redirectFor(session, Uri.parse(location));

  // '/socio/' (7 caracteres) más 1993 letras: 2000 en total, el máximo.
  final longest = '/socio/${'a' * 1993}';
  // Uno más que el máximo: 2001.
  final tooLong = '/socio/${'a' * 1994}';

  group('verificando la sesión', () {
    test('una pantalla con id va a la carga con su destino', () {
      expect(
        at(checking, '/socio/consultas/5'),
        '/?destino=%2Fsocio%2Fconsultas%2F5',
      );
    });

    test('el destino conserva la query', () {
      expect(
        at(checking, '/socio/cartelera/7?desde=cartelera'),
        '/?destino=%2Fsocio%2Fcartelera%2F7%3Fdesde%3Dcartelera',
      );
      expect(
        at(checking, '/login?acceso=empleado'),
        '/?destino=%2Flogin%3Facceso%3Dempleado',
      );
    });

    test('la carga, con o sin destino, se queda', () {
      expect(at(checking, '/'), isNull);
      expect(at(checking, '/?destino=%2Fsocio%2Fconsultas'), isNull);
    });

    test('los enlaces del correo no cambian', () {
      expect(at(checking, '/primer-ingreso?token=x'), isNull);
      expect(at(checking, '/recuperacion?token=x'), isNull);
      expect(at(checking, '/cambio-correo?token=x'), isNull);
    });

    test(
      'una dirección de más de 2000 caracteres va a la carga sin destino',
      () {
        expect(longest.length, 2000);
        expect(tooLong.length, 2001);
        expect(at(checking, tooLong), '/');
      },
    );
  });

  group('con sesión, el destino pasa por el guardián', () {
    test('el socio vuelve a su consulta', () {
      expect(
        at(signedIn(UserRole.socio), '/?destino=%2Fsocio%2Fconsultas%2F5'),
        '/socio/consultas/5',
      );
    });

    test('el destino vuelve con su query', () {
      expect(
        at(
          signedIn(UserRole.socio),
          '/?destino=%2Fsocio%2Fcartelera%2F7%3Fdesde%3Dcartelera',
        ),
        '/socio/cartelera/7?desde=cartelera',
      );
    });

    test('el administrador vuelve a la corrección de un usuario', () {
      expect(
        at(
          signedIn(UserRole.administrador),
          '/?destino=%2Fadmin%2Fusuarios%2F12%2Fcorregir',
        ),
        '/admin/usuarios/12/corregir',
      );
    });

    test('el médico vuelve al resultado de una consulta', () {
      expect(
        at(
          signedIn(UserRole.medico),
          '/?destino=%2Fmedico%2Fconsultas%2F9%2Fresultado',
        ),
        '/medico/consultas/9/resultado',
      );
    });

    test('cualquier rol vuelve a editar su cuenta', () {
      expect(
        at(signedIn(UserRole.funcionario), '/?destino=%2Fcuenta%2Feditar'),
        '/cuenta/editar',
      );
    });

    test('una pantalla de otro rol lleva al Inicio del propio', () {
      expect(
        at(signedIn(UserRole.socio), '/?destino=%2Fadmin%2Fusuarios'),
        '/socio/inicio',
      );
    });

    test('quien no es administrador no crea novedades: va a su Cartelera', () {
      expect(
        at(signedIn(UserRole.socio), '/?destino=%2Fsocio%2Fcartelera%2Fnueva'),
        '/socio/cartelera',
      );
    });

    test('el login como destino lleva al Inicio', () {
      expect(
        at(
          signedIn(UserRole.funcionario),
          '/?destino=%2Flogin%3Facceso%3Dempleado',
        ),
        '/funcionario/inicio',
      );
    });

    test('un destino de 2000 caracteres se acepta', () {
      expect(
        at(
          signedIn(UserRole.socio),
          '/?destino=${Uri.encodeQueryComponent(longest)}',
        ),
        longest,
      );
    });
  });

  group('con sesión, un destino inválido lleva al Inicio', () {
    final invalid = {
      'vacío': '',
      'sin barra inicial': 'socio%2Fconsultas',
      'dos barras': '%2F%2Fevil.example%2Fx',
      'barra invertida': '%2F%5Cevil.example',
      'con esquema': 'https%3A%2F%2Fevil.example',
      'con "://" en la query': '%2Fsocio%2Fx%3Fu%3Dhttps%3A%2F%2Fevil.example',
      'javascript': 'javascript%3Aalert(1)',
      'con un espacio': '%2Fsocio%2Fconsultas%205',
      'con un salto de línea': '%2Fsocio%2Fconsultas%0A',
      'con un tabulador': '%2Fsocio%2F%09consultas',
      'la raíz sola': '%2F',
      'la raíz con otra query': '%2F%3Fx%3D1',
      'otro destino': '%2F%3Fdestino%3D%252Fsocio%252Fconsultas',
    };
    for (final entry in invalid.entries) {
      test(entry.key, () {
        expect(
          at(signedIn(UserRole.socio), '/?destino=${entry.value}'),
          '/socio/inicio',
        );
      });
    }

    test('de más de 2000 caracteres', () {
      expect(
        at(
          signedIn(UserRole.socio),
          '/?destino=${Uri.encodeQueryComponent(tooLong)}',
        ),
        '/socio/inicio',
      );
    });
  });

  group('sin sesión', () {
    test('el login con el acceso de empleados se restaura', () {
      expect(
        at(anonymous, '/?destino=%2Flogin%3Facceso%3Dempleado'),
        '/login?acceso=empleado',
      );
    });

    test('el login sin query se restaura', () {
      expect(at(anonymous, '/?destino=%2Flogin'), '/login');
    });

    test('cualquier otra pantalla va al login sin query', () {
      expect(at(anonymous, '/?destino=%2Fsocio%2Fconsultas'), '/login');
      expect(at(anonymous, '/?destino=%2Fcuenta%2Feditar'), '/login');
      expect(
        at(anonymous, '/?destino=%2Fprimer-ingreso%3Ftoken%3Dx'),
        '/login',
      );
    });

    test('un destino inválido va al login sin query', () {
      expect(at(anonymous, '/?destino=%2F%2Flogin'), '/login');
      expect(
        at(anonymous, '/?destino=%2Flogin%3Fu%3Dhttps%3A%2F%2Fevil.example'),
        '/login',
      );
    });

    test('una pantalla con sesión que se cierra va al login sin destino', () {
      expect(at(anonymous, '/socio/consultas/5'), '/login');
      expect(at(anonymous, '/cuenta/editar'), '/login');
    });
  });
}
