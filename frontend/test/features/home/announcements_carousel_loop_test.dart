import 'package:agenda_medica/features/home/widgets/announcements_carousel.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/models/announcement.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/load_roboto.dart';

Announcement _news(int id, {bool cover = false, String? summary}) =>
    Announcement(
      id: id,
      title: 'Novedad $id',
      summary: summary,
      coverUrl: cover ? 'https://example.invalid/portada-$id.png' : null,
      coverImageId: cover ? 100 + id : null,
      publishedAt: DateTime.utc(2026, 11, id),
    );

/// Una precarga que termina enseguida y anota las portadas pedidas, en orden.
class _Precache {
  final urls = <String>[];

  Future<void> call(BuildContext context, ImageProvider provider) {
    urls.add((provider as dynamic).url as String);
    return Future<void>.value();
  }
}

Future<void> _pump(
  WidgetTester tester,
  List<Announcement> items, {
  double width = 800,
  double scale = 1,
  AnnouncementImagePrecache? precache,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: AnnouncementsCarousel(
            announcements: items,
            onOpen: (_) {},
            precache: precache ?? (context, provider) async {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

final _next = find.byTooltip('Novedad siguiente');
final _previous = find.byTooltip('Novedad anterior');

Finder _visible(int id) => find.text('Novedad $id').hitTestable();

/// El botón (no el `Tooltip` que lo envuelve) con ese texto de ayuda.
IconButton _button(WidgetTester tester, String tooltip) =>
    tester.widget<IconButton>(
      find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == tooltip,
      ),
    );

bool _isActiveDot(WidgetTester tester, int position, int count) =>
    _button(tester, 'Novedad $position de $count').isSelected!;

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRoboto);

  group('el carrusel da la vuelta', () {
    testWidgets('con tres novedades, desde la tercera Siguiente muestra la '
        'primera', (tester) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);
      await _tapAndSettle(tester, _next);
      await _tapAndSettle(tester, _next);
      expect(_visible(3), findsOneWidget);
      expect(_isActiveDot(tester, 3, 3), isTrue);

      await _tapAndSettle(tester, _next);

      expect(_visible(1), findsOneWidget);
      expect(_visible(3), findsNothing);
      expect(_isActiveDot(tester, 1, 3), isTrue);
      expect(_isActiveDot(tester, 3, 3), isFalse);
    });

    testWidgets('con tres novedades, desde la primera Anterior muestra la '
        'tercera', (tester) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);
      expect(_visible(1), findsOneWidget);
      expect(_isActiveDot(tester, 1, 3), isTrue);

      await _tapAndSettle(tester, _previous);

      expect(_visible(3), findsOneWidget);
      expect(_visible(1), findsNothing);
      expect(_isActiveDot(tester, 3, 3), isTrue);
      expect(_isActiveDot(tester, 1, 3), isFalse);
    });

    testWidgets('las flechas nunca quedan apagadas', (tester) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);
      for (var step = 0; step < 4; step++) {
        expect(_button(tester, 'Novedad anterior').onPressed, isNotNull);
        expect(_button(tester, 'Novedad siguiente').onPressed, isNotNull);
        await _tapAndSettle(tester, _next);
      }
    });

    testWidgets('dos vueltas completas hacia adelante recorren 1, 2, 3, 1, '
        '2, 3', (tester) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);
      final seen = <int>[];
      for (var step = 0; step < 6; step++) {
        for (final id in [1, 2, 3]) {
          if (_visible(id).evaluate().isNotEmpty) seen.add(id);
        }
        await _tapAndSettle(tester, _next);
      }
      expect(seen, [1, 2, 3, 1, 2, 3]);
    });

    testWidgets('con cinco novedades, Anterior desde la primera y Siguiente '
        'desde la última van al extremo contrario', (tester) async {
      await _pump(tester, [for (var id = 1; id <= 5; id++) _news(id)]);

      await _tapAndSettle(tester, _previous);
      expect(_visible(5), findsOneWidget);
      expect(_isActiveDot(tester, 5, 5), isTrue);

      await _tapAndSettle(tester, _next);
      expect(_visible(1), findsOneWidget);
      expect(_isActiveDot(tester, 1, 5), isTrue);
    });

    testWidgets('el indicador lleva a su novedad desde cualquier posición', (
      tester,
    ) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);
      await _tapAndSettle(tester, _previous);
      expect(_visible(3), findsOneWidget);

      await _tapAndSettle(tester, find.byTooltip('Novedad 2 de 3'));
      expect(_visible(2), findsOneWidget);
      expect(_isActiveDot(tester, 2, 3), isTrue);

      await _tapAndSettle(tester, find.byTooltip('Novedad 1 de 3'));
      expect(_visible(1), findsOneWidget);
      expect(_isActiveDot(tester, 1, 3), isTrue);
    });

    testWidgets('deslizar desde la última también da la vuelta', (
      tester,
    ) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);
      await _tapAndSettle(tester, _previous);
      expect(_visible(3), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(_visible(1), findsOneWidget);
      expect(_isActiveDot(tester, 1, 3), isTrue);
    });

    testWidgets('deslizar desde la primera hacia atrás da la vuelta', (
      tester,
    ) async {
      await _pump(tester, [_news(1), _news(2), _news(3)]);

      await tester.drag(find.byType(PageView), const Offset(600, 0));
      await tester.pumpAndSettle();

      expect(_visible(3), findsOneWidget);
      expect(_isActiveDot(tester, 3, 3), isTrue);
    });
  });

  group('una o dos novedades', () {
    testWidgets('con una sola no hay flechas ni indicadores', (tester) async {
      await _pump(tester, [_news(1)]);

      expect(_visible(1), findsOneWidget);
      expect(_next, findsNothing);
      expect(_previous, findsNothing);
      expect(find.byTooltip('Novedad 1 de 1'), findsNothing);
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('con una sola no se puede deslizar a ninguna otra', (
      tester,
    ) async {
      await _pump(tester, [_news(1)]);

      await tester.drag(find.byType(PageView), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(600, 0));
      await tester.pumpAndSettle();

      expect(_visible(1), findsOneWidget);
    });

    testWidgets('con dos existen las flechas y los dos indicadores y se '
        'alternan', (tester) async {
      await _pump(tester, [_news(1), _news(2)]);

      expect(_next, findsOneWidget);
      expect(_previous, findsOneWidget);
      expect(find.byTooltip('Novedad 1 de 2'), findsOneWidget);
      expect(find.byTooltip('Novedad 2 de 2'), findsOneWidget);
      expect(_visible(1), findsOneWidget);

      await _tapAndSettle(tester, _next);
      expect(_visible(2), findsOneWidget);
      expect(_isActiveDot(tester, 2, 2), isTrue);

      await _tapAndSettle(tester, _next);
      expect(_visible(1), findsOneWidget);
      expect(_isActiveDot(tester, 1, 2), isTrue);

      await _tapAndSettle(tester, _previous);
      expect(_visible(2), findsOneWidget);
      await _tapAndSettle(tester, _previous);
      expect(_visible(1), findsOneWidget);
    });
  });

  group('la precarga cuenta la vuelta', () {
    test('la anterior de la primera es la última', () {
      expect(carouselPrefetchOrder(visible: 0, count: 5), [0, 1, 4, 2, 3]);
      expect(carouselPrefetchOrder(visible: 0, count: 3), [0, 1, 2]);
    });

    test('la siguiente de la última es la primera', () {
      expect(carouselPrefetchOrder(visible: 4, count: 5), [4, 0, 3, 1, 2]);
      expect(carouselPrefetchOrder(visible: 2, count: 3), [2, 0, 1]);
    });

    test('con dos portadas no repite', () {
      expect(carouselPrefetchOrder(visible: 0, count: 2), [0, 1]);
      expect(carouselPrefetchOrder(visible: 1, count: 2), [1, 0]);
    });

    test('con una portada o ninguna', () {
      expect(carouselPrefetchOrder(visible: 0, count: 1), [0]);
      expect(carouselPrefetchOrder(visible: 0, count: 0), isEmpty);
    });

    testWidgets('con cinco portadas se pide primero la visible, la siguiente '
        'y la anterior de la vuelta', (tester) async {
      final precache = _Precache();

      await _pump(tester, [
        for (var id = 1; id <= 5; id++) _news(id, cover: true),
      ], precache: precache.call);
      await tester.pump();

      expect(precache.urls, [
        'https://example.invalid/portada-1.png',
        'https://example.invalid/portada-2.png',
        'https://example.invalid/portada-5.png',
        'https://example.invalid/portada-3.png',
        'https://example.invalid/portada-4.png',
      ]);
    });
  });

  group('a 320 px con Roboto y texto al doble', () {
    testWidgets('el carrusel con tres novedades largas no desborda ni al dar '
        'la vuelta', (tester) async {
      const long =
          'Una novedad con un título y un resumen bastante largos para '
          'comprobar que nada se corta ni se desborda en una pantalla angosta';
      await _pump(
        tester,
        [for (var id = 1; id <= 3; id++) _news(id, summary: long)],
        width: 320,
        scale: 2,
      );
      expect(tester.takeException(), isNull);

      await _tapAndSettle(tester, _previous);
      expect(tester.takeException(), isNull);
      await _tapAndSettle(tester, _next);
      expect(tester.takeException(), isNull);
      expect(_next, findsOneWidget);
      final rect = tester.getRect(_next);
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.left, greaterThanOrEqualTo(0));
    });
  });
}
