import 'dart:async';

import 'package:agenda_medica/core/network/api_exception.dart';
import 'package:agenda_medica/core/router/app_sections.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/models/announcement_detail.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/load_roboto.dart';
import '../../helpers/pump_app.dart';
import 'admin_test_support.dart';

typedef _Repo = AdminTestRepo;

/// Las URL que pidió alguna imagen; la descarga nunca termina.
final List<String> _requested = [];

class _Source extends ImageProvider<_Source> {
  _Source(this.url);

  final String url;

  @override
  Future<_Source> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Source key, ImageDecoderCallback decode) {
    _requested.add(url);
    return OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
  }

  @override
  bool operator ==(Object other) => other is _Source && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

/// La 30 (vigente) con miniatura, la 20 (programada) solo con el original y la
/// 10 (vencida) sin imágenes.
_Repo _coverRepo({String thumbnail = 'https://example.invalid/mini-30.jpg'}) =>
    _Repo(
      seed: [
        adminTestEntry(
          30,
          'Jornada de vacunación',
          published: DateTime.utc(2026, 11, 12, 12),
          until: DateTime.utc(2026, 12, 1, 3),
          images: [
            AnnouncementImage(
              id: 101,
              order: 0,
              url: 'https://example.invalid/grande-30.png',
              thumbnailUrl: thumbnail,
            ),
          ],
        ),
        adminTestEntry(
          20,
          'Horarios de verano',
          published: DateTime.utc(2026, 11, 10, 12),
          from: DateTime.utc(2026, 11, 20, 3),
          until: DateTime.utc(2026, 11, 21, 2, 59),
          images: const [
            AnnouncementImage(
              id: 102,
              order: 0,
              url: 'https://example.invalid/grande-20.png',
            ),
          ],
        ),
        adminTestEntry(
          10,
          'Campaña anterior',
          published: DateTime.utc(2026, 10, 1, 12),
          until: DateTime.utc(2026, 11, 1, 3),
        ),
      ],
    );

Finder _cover(int id) => find.byKey(ValueKey('admin-announcement-cover-$id'));

Finder _coverImage(int id) =>
    find.descendant(of: _card(id), matching: find.byType(Image));

Finder _marker(int id) =>
    find.byKey(ValueKey('admin-announcement-cover-placeholder-$id'));

Future<ProviderContainer> _pump(
  WidgetTester tester,
  AdminTestRepo repo, {
  double width = 1280,
  double scale = 1,
  UserRole role = UserRole.administrador,
}) => pumpAdminScreen(tester, repo, width: width, scale: scale, role: role);

Finder _card(int id) => find.byKey(ValueKey('admin-announcement-$id'));

Finder _inCard(int id, String text) =>
    find.descendant(of: _card(id), matching: find.text(text));

Finder _delete(int id) => find.byKey(ValueKey('admin-delete-$id'));

Future<void> _tapDelete(WidgetTester tester, int id) async {
  await tester.ensureVisible(_delete(id));
  await tester.tap(_delete(id));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRoboto);

  group('miniatura de la portada', () {
    setUp(() {
      _requested.clear();
      announcementSourceBuilder = _Source.new;
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
    });

    tearDown(() => announcementSourceBuilder = announcementImageSource);

    for (final (width, size) in [
      (1280.0, const Size(144, 112)),
      (400.0, const Size(72, 88)),
    ]) {
      testWidgets('con $width dp la fila con miniatura pide solo la miniatura '
          'y el bloque mide $size', (tester) async {
        await _pump(tester, _coverRepo(), width: width);

        final image = tester.widget<Image>(_coverImage(30));
        final provider = image.image as AnnouncementImageProvider;
        expect(provider.url, 'https://example.invalid/mini-30.jpg');
        expect(provider.variant, AnnouncementImageVariant.thumbnail);
        expect(provider.imageId, 101);
        expect(_requested, ['https://example.invalid/mini-30.jpg']);
        expect(tester.getSize(_cover(30)), size);
      });
    }

    testWidgets('una novedad sin imágenes muestra el marcador y no pide '
        'nada', (tester) async {
      await _pump(tester, _coverRepo());

      expect(_marker(10), findsOneWidget);
      expect(
        find.descendant(
          of: _marker(10),
          matching: find.byIcon(Icons.campaign_outlined),
        ),
        findsOneWidget,
      );
      expect(_coverImage(10), findsNothing);
      expect(tester.getSize(_cover(10)), const Size(144, 112));
    });

    testWidgets('con imagen pero sin miniatura muestra el marcador y no baja '
        'el original', (tester) async {
      await _pump(tester, _coverRepo());

      expect(_marker(20), findsOneWidget);
      expect(_coverImage(20), findsNothing);
      expect(
        _requested,
        isNot(contains('https://example.invalid/grande-20.png')),
      );
      expect(
        _requested.contains('https://example.invalid/grande-30.png'),
        isFalse,
      );
    });

    testWidgets('el marcador usa el color de fondo de la lista de socios', (
      tester,
    ) async {
      await _pump(tester, _coverRepo());

      final box = tester.widget<ColoredBox>(_marker(10));
      expect(
        box.color,
        Theme.of(tester.element(_card(10))).colorScheme.primaryContainer,
      );
    });

    testWidgets('si la imagen no se puede bajar la fila sigue entera con el '
        'marcador', (tester) async {
      announcementSourceBuilder = announcementImageSource;
      await _pump(
        tester,
        _coverRepo(thumbnail: 'https://example.invalid/mini-roto.jpg'),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_card(30), findsOneWidget);
      expect(_marker(30), findsOneWidget);
      expect(_inCard(30, 'Jornada de vacunación'), findsOneWidget);
      expect(_inCard(30, 'Vigente'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-view-30')), findsOneWidget);
    });

    testWidgets('a 320 px y texto al doble con miniatura no se desborda', (
      tester,
    ) async {
      await _pump(tester, _coverRepo(), width: 320, scale: 2);

      for (final key in [
        'admin-view-30',
        'admin-edit-30',
        'admin-validity-30',
        'admin-delete-30',
      ]) {
        final finder = find.byKey(ValueKey(key));
        await tester.ensureVisible(finder);
        final rect = tester.getRect(finder);
        expect(rect.left, greaterThanOrEqualTo(0), reason: key);
        expect(rect.right, lessThanOrEqualTo(320), reason: key);
      }
      await tester.ensureVisible(_cover(30));
      final cover = tester.getRect(_cover(30));
      expect(cover.left, greaterThanOrEqualTo(0));
      expect(cover.right, lessThanOrEqualTo(320));
      expect(_coverImage(30), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('el título de la pantalla es Cartelera', (tester) async {
    await _pump(tester, _Repo());

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Cartelera'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('cada novedad muestra su estado como texto', (tester) async {
    await _pump(tester, _Repo());

    expect(_inCard(30, 'Vigente'), findsOneWidget);
    expect(_inCard(20, 'Programado'), findsOneWidget);
    expect(_inCard(10, 'Vencido'), findsOneWidget);
    // El estado no se confunde con el de otra fila.
    expect(_inCard(30, 'Vencido'), findsNothing);
    expect(_inCard(10, 'Vigente'), findsNothing);
  });

  testWidgets('muestra las novedades en el orden del servidor', (tester) async {
    await _pump(tester, _Repo());

    final tops = [
      for (final id in [30, 20, 10]) tester.getTopLeft(_card(id)).dy,
    ];
    expect(tops[0], lessThan(tops[1]));
    expect(tops[1], lessThan(tops[2]));
  });

  testWidgets('muestra las fechas de vigencia en hora de Uruguay', (
    tester,
  ) async {
    await _pump(tester, _Repo());

    expect(_inCard(30, 'Se ve desde: la publicación'), findsOneWidget);
    expect(_inCard(30, 'Se deja de ver: 01/12/2026 00:00'), findsOneWidget);
    expect(_inCard(20, 'Se ve desde: 20/11/2026 00:00'), findsOneWidget);
    expect(_inCard(20, 'Se deja de ver: 20/11/2026 23:59'), findsOneWidget);
    expect(_inCard(10, 'Se deja de ver: 01/11/2026 00:00'), findsOneWidget);
  });

  testWidgets('muestra la posición en el carrusel solo si la tiene', (
    tester,
  ) async {
    await _pump(tester, _Repo());

    expect(_inCard(30, 'En el carrusel: posición 2'), findsOneWidget);
    expect(find.textContaining('En el carrusel'), findsOneWidget);
  });

  testWidgets('mientras carga muestra el aviso de carga', (tester) async {
    final repo = _Repo()..listPending = Completer<void>();
    await _pump(tester, repo);

    expect(find.text('Cargando novedades…'), findsOneWidget);

    repo.listPending!.complete();
    await tester.pumpAndSettle();
    expect(_card(30), findsOneWidget);
  });

  testWidgets('sin novedades muestra el aviso de vacío', (tester) async {
    await _pump(tester, _Repo(seed: const []));

    expect(find.text('Todavía no hay novedades publicadas.'), findsOneWidget);
  });

  testWidgets('un error muestra el mensaje y permite reintentar', (
    tester,
  ) async {
    final repo = _Repo()
      ..listError = const ApiException('Servicio de prueba caído');
    await _pump(tester, repo);

    expect(find.text('No pudimos cargar las novedades.'), findsOneWidget);
    expect(find.text('Servicio de prueba caído'), findsOneWidget);

    repo.listError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(_card(30), findsOneWidget);
    expect(find.text('No pudimos cargar las novedades.'), findsNothing);
    expect(repo.listCalls, 2);
  });

  group('eliminar', () {
    testWidgets('pide confirmación y avisa que es definitivo', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo);

      await _tapDelete(tester, 20);

      expect(find.text('¿Eliminar esta novedad?'), findsOneWidget);
      expect(find.textContaining('para siempre'), findsOneWidget);
      expect(find.textContaining('cartelera y del carrusel'), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
      expect(find.text('Eliminar novedad'), findsOneWidget);
      expect(repo.calls, isEmpty);
    });

    testWidgets('volver no elimina nada', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo);
      await _tapDelete(tester, 20);

      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();

      expect(repo.calls, isEmpty);
      expect(_card(20), findsOneWidget);
      expect(find.text('¿Eliminar esta novedad?'), findsNothing);
    });

    testWidgets('confirmar elimina, quita la fila y avisa', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo);
      await _tapDelete(tester, 20);

      await tester.tap(find.text('Eliminar novedad'));
      await tester.pumpAndSettle();

      expect(repo.calls, ['delete:20']);
      expect(_card(20), findsNothing);
      expect(_card(30), findsOneWidget);
      expect(find.text('Novedad eliminada'), findsOneWidget);
    });

    testWidgets('si otro administrador ya la eliminó, muestra el mensaje y '
        'actualiza la lista', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo);
      await repo.deleteBehindTheScenes(20);
      await _tapDelete(tester, 20);

      await tester.tap(find.text('Eliminar novedad'));
      await tester.pumpAndSettle();

      expect(find.text('Anuncio no encontrado'), findsOneWidget);
      expect(_card(20), findsNothing);
      expect(_card(30), findsOneWidget);
    });

    testWidgets('un error del servidor se muestra y la fila queda', (
      tester,
    ) async {
      final repo = _Repo()
        ..deleteError = const ApiException(
          'No pudimos eliminar, probá de nuevo',
        );
      await _pump(tester, repo);
      await _tapDelete(tester, 20);

      await tester.tap(find.text('Eliminar novedad'));
      await tester.pumpAndSettle();

      expect(find.text('No pudimos eliminar, probá de nuevo'), findsOneWidget);
      expect(_card(20), findsOneWidget);
    });

    testWidgets('mientras elimina, los botones quedan deshabilitados y no se '
        'duplica el envío', (tester) async {
      final repo = _Repo()..deletePending = Completer<void>();
      await _pump(tester, repo);
      await _tapDelete(tester, 20);

      await tester.tap(find.text('Eliminar novedad'));
      // El diálogo termina de cerrarse; la eliminación sigue pendiente.
      await tester.pumpAndSettle();

      for (final id in [30, 20, 10]) {
        expect(
          tester.widget<TextButton>(_delete(id)).onPressed,
          isNull,
          reason: 'eliminar $id',
        );
      }
      await tester.tap(_delete(20), warnIfMissed: false);
      await tester.pump();
      expect(find.text('¿Eliminar esta novedad?'), findsNothing);
      expect(repo.calls, ['delete:20']);

      repo.deletePending!.complete();
      await tester.pumpAndSettle();
      expect(_card(20), findsNothing);
      expect(repo.calls, ['delete:20']);
    });
  });

  group('Ver el detalle', () {
    Finder view(int id) => find.byKey(ValueKey('admin-view-$id'));

    testWidgets('el botón Ver aparece en vigentes, programadas y vencidas', (
      tester,
    ) async {
      await _pump(tester, _Repo());

      for (final id in [30, 20, 10]) {
        expect(
          find.descendant(of: _card(id), matching: find.text('Ver')),
          findsOneWidget,
          reason: 'novedad $id',
        );
        expect(view(id), findsOneWidget, reason: 'novedad $id');
      }
      expect(find.text('Ver'), findsNWidgets(3));
    });

    testWidgets('Ver abre el detalle de esa novedad', (tester) async {
      final repo = _Repo();
      final container = await _pump(tester, repo);

      await tester.ensureVisible(view(30));
      await tester.tap(view(30));
      await tester.pumpAndSettle();

      expect(locationOf(container), '/admin/cartelera/30?desde=cartelera');
      expect(repo.adminDetailIds, [30]);
      expect(repo.detailIds, isEmpty);
      expect(find.text('Jornada de vacunación'), findsOneWidget);
      expect(find.text('Texto 30'), findsOneWidget);
    });

    testWidgets('Ver abre el detalle de una vencida y de una programada sin '
        'usar el endpoint público', (tester) async {
      final repo = _Repo();
      final container = await _pump(tester, repo);

      await tester.ensureVisible(view(10));
      await tester.tap(view(10));
      await tester.pumpAndSettle();

      expect(locationOf(container), '/admin/cartelera/10?desde=cartelera');
      expect(find.text('Campaña anterior'), findsOneWidget);
      expect(find.text('Texto 10'), findsOneWidget);
      expect(find.text('Vencido'), findsOneWidget);

      await tester.tap(find.text('Volver a novedades').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(view(20));
      await tester.tap(view(20));
      await tester.pumpAndSettle();

      expect(locationOf(container), '/admin/cartelera/20?desde=cartelera');
      expect(find.text('Horarios de verano'), findsOneWidget);
      expect(find.text('Texto 20'), findsOneWidget);
      expect(find.text('Programado'), findsOneWidget);
      expect(repo.adminDetailIds, [10, 20]);
      expect(repo.detailIds, isEmpty);
    });

    testWidgets('volver desde el detalle regresa a la Cartelera', (
      tester,
    ) async {
      final container = await _pump(tester, _Repo());
      await tester.ensureVisible(view(30));
      await tester.tap(view(30));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Volver a novedades'));
      await tester.pumpAndSettle();

      expect(locationOf(container), '/admin/cartelera');
      expect(_card(30), findsOneWidget);
    });

    testWidgets('si el detalle responde 404 muestra el mensaje y la lista se '
        'recarga al volver', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo);
      final loadsBefore = repo.listCalls;
      // Se eliminó mientras la lista seguía abierta.
      await repo.deleteBehindTheScenes(30);

      await tester.ensureVisible(view(30));
      await tester.tap(view(30));
      await tester.pumpAndSettle();

      expect(find.text('No encontramos esta novedad.'), findsOneWidget);

      await tester.tap(find.text('Volver a novedades'));
      await tester.pumpAndSettle();

      expect(repo.listCalls, greaterThan(loadsBefore));
      expect(_card(30), findsNothing);
      expect(_card(20), findsOneWidget);
    });

    testWidgets('con una vigente a 320 px y texto al doble no se corta', (
      tester,
    ) async {
      await _pump(tester, _Repo(), width: 320, scale: 2);

      for (final key in [
        'admin-view-30',
        'admin-validity-30',
        'admin-delete-30',
      ]) {
        final finder = find.byKey(ValueKey(key));
        await tester.ensureVisible(finder);
        final rect = tester.getRect(finder);
        expect(rect.left, greaterThanOrEqualTo(0), reason: key);
        expect(rect.right, lessThanOrEqualTo(320), reason: key);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('navegación', () {
    for (final role in [
      UserRole.socio,
      UserRole.funcionario,
      UserRole.medico,
    ]) {
      for (final path in [
        '/admin/cartelera/carrusel',
        '/admin/cartelera/20/vigencia',
      ]) {
        testWidgets('${role.name} no llega a $path', (tester) async {
          final container = await _pump(tester, _Repo(), role: role);

          await goTo(tester, container, path);

          expect(locationOf(container), role.homePath);
        });
      }
    }
  });

  group('a 320 px con texto al doble', () {
    testWidgets('las acciones y los textos no se cortan ni desbordan', (
      tester,
    ) async {
      await _pump(tester, _Repo(), width: 320, scale: 2);

      expect(tester.takeException(), isNull);
      for (final id in [30, 20, 10]) {
        for (final key in ['admin-validity-$id', 'admin-delete-$id']) {
          final finder = find.byKey(ValueKey(key));
          await tester.ensureVisible(finder);
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(0), reason: key);
          expect(rect.right, lessThanOrEqualTo(320), reason: key);
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('el diálogo de confirmación cabe sin desbordar', (
      tester,
    ) async {
      await _pump(tester, _Repo(), width: 320, scale: 2);

      await _tapDelete(tester, 20);

      expect(find.text('Eliminar novedad'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
