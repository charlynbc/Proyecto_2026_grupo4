import 'dart:async';

import 'package:agenda_medica/features/home/widgets/announcements_carousel.dart';
import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/models/announcement.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Pair = (String url, AnnouncementImageVariant variant);

String _mini(int n) => 'https://example.invalid/mini-$n.jpg';
String _big(int n) => 'https://example.invalid/grande-$n.png';

Announcement _news(int id, {bool thumbnail = true}) => Announcement(
  id: id,
  title: 'Novedad $id',
  publishedAt: DateTime.utc(2026, 11, 1),
  coverUrl: _big(id),
  coverImageId: 100 + id,
  coverThumbnailUrl: thumbnail ? _mini(id) : null,
);

/// Anota qué se baja de verdad para dibujar, sin red ni respuesta.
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

/// Una precarga que termina enseguida y anota (URL, variante) en orden.
class _Instant {
  final calls = <_Pair>[];

  Future<void> call(BuildContext context, ImageProvider provider) {
    final p = provider as AnnouncementImageProvider;
    expect(p.cacheWidth, 1280);
    calls.add((p.url, p.variant));
    return Future<void>.value();
  }
}

/// Una precarga que queda pendiente hasta que la prueba la completa.
class _Gate {
  final calls = <_Pair>[];
  final pending = <Completer<void>>[];

  Future<void> call(BuildContext context, ImageProvider provider) {
    final p = provider as AnnouncementImageProvider;
    calls.add((p.url, p.variant));
    final done = Completer<void>();
    pending.add(done);
    return done.future;
  }

  void complete(int index) => pending[index].complete();
}

Future<void> _pump(
  WidgetTester tester,
  List<Announcement> items,
  AnnouncementImagePrecache precache, {
  double width = 1000,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AnnouncementsCarousel(
            announcements: items,
            onOpen: (_) {},
            precache: precache,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _resize(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1600);
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

/// Las imágenes que dibuja la tarjeta visible, de abajo hacia arriba.
List<_Pair> _shown(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(find.byType(Image)))
    (
      (image.image as AnnouncementImageProvider).url,
      (image.image as AnnouncementImageProvider).variant,
    ),
];

const _thumb = AnnouncementImageVariant.thumbnail;
const _orig = AnnouncementImageVariant.original;

void main() {
  setUp(() {
    _requested.clear();
    announcementSourceBuilder = _Source.new;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  tearDown(() => announcementSourceBuilder = announcementImageSource);

  group('lo que se dibuja', () {
    testWidgets('a 390 dp con miniatura baja solo la miniatura', (
      tester,
    ) async {
      await _pump(tester, [_news(1)], _Instant().call, width: 390);

      expect(_shown(tester), [(_mini(1), _thumb)]);
      expect(_requested, [_mini(1)]);
    });

    testWidgets('a 719 dp sigue siendo angosto', (tester) async {
      await _pump(tester, [_news(1)], _Instant().call, width: 719);

      expect(_shown(tester), [(_mini(1), _thumb)]);
      expect(_requested.contains(_big(1)), isFalse);
    });

    testWidgets('a 390 dp sin miniatura baja el original', (tester) async {
      await _pump(
        tester,
        [_news(1, thumbnail: false)],
        _Instant().call,
        width: 390,
      );

      expect(_shown(tester), [(_big(1), _orig)]);
      expect(_requested, [_big(1)]);
    });

    testWidgets('a 1000 dp con miniatura dibuja las dos capas', (tester) async {
      await _pump(tester, [_news(1)], _Instant().call);

      expect(_shown(tester), [(_mini(1), _thumb), (_big(1), _orig)]);
      expect(_requested.toSet(), {_mini(1), _big(1)});
    });

    testWidgets('a 720 dp ya es ancho', (tester) async {
      await _pump(tester, [_news(1)], _Instant().call, width: 720);

      expect(_shown(tester), [(_mini(1), _thumb), (_big(1), _orig)]);
    });

    testWidgets('a 1000 dp sin miniatura dibuja una sola capa original', (
      tester,
    ) async {
      await _pump(tester, [_news(1, thumbnail: false)], _Instant().call);

      expect(_shown(tester), [(_big(1), _orig)]);
    });

    testWidgets('sin portada se ve el ícono de campaña', (tester) async {
      final item = Announcement(id: 4, publishedAt: DateTime.utc(2026, 11, 1));
      await _pump(tester, [item], _Instant().call);

      expect(find.byKey(const Key('announcement-placeholder-4')), findsOne);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('precarga', () {
    testWidgets('en ancho, con 5 portadas con miniatura: las 5 miniaturas en '
        'el orden de la vuelta y después los 5 originales', (tester) async {
      final precache = _Instant();
      await _pump(tester, [
        for (var i = 1; i <= 5; i++) _news(i),
      ], precache.call);

      expect(precache.calls, [
        (_mini(1), _thumb),
        (_mini(2), _thumb),
        (_mini(5), _thumb),
        (_mini(3), _thumb),
        (_mini(4), _thumb),
        (_big(1), _orig),
        (_big(2), _orig),
        (_big(5), _orig),
        (_big(3), _orig),
        (_big(4), _orig),
      ]);
    });

    testWidgets('en angosto, con 5 portadas: solo las 5 miniaturas', (
      tester,
    ) async {
      final precache = _Instant();
      await _pump(
        tester,
        [for (var i = 1; i <= 5; i++) _news(i)],
        precache.call,
        width: 390,
      );

      expect(precache.calls, [
        (_mini(1), _thumb),
        (_mini(2), _thumb),
        (_mini(5), _thumb),
        (_mini(3), _thumb),
        (_mini(4), _thumb),
      ]);
    });

    testWidgets('las sin miniatura precargan su original en el primer tramo, '
        'en su turno', (tester) async {
      final precache = _Instant();
      await _pump(tester, [
        _news(1),
        _news(2, thumbnail: false),
        _news(3),
      ], precache.call);

      expect(precache.calls, [
        (_mini(1), _thumb),
        (_big(2), _orig),
        (_mini(3), _thumb),
        (_big(1), _orig),
        (_big(3), _orig),
      ]);
    });

    testWidgets('en angosto, las sin miniatura precargan el original', (
      tester,
    ) async {
      final precache = _Instant();
      await _pump(
        tester,
        [_news(1), _news(2, thumbnail: false)],
        precache.call,
        width: 390,
      );

      expect(precache.calls, [(_mini(1), _thumb), (_big(2), _orig)]);
    });

    testWidgets('precarga exactamente lo que dibuja la tarjeta visible', (
      tester,
    ) async {
      final precache = _Instant();
      await _pump(tester, [_news(1)], precache.call);

      expect(precache.calls, _shown(tester));
    });

    testWidgets('el original no se pide antes que las miniaturas, y la '
        'miniatura de la visible va primero', (tester) async {
      final gate = _Gate();
      await _pump(tester, [_news(1), _news(2)], gate.call);
      expect(gate.calls, [(_mini(1), _thumb)]);

      gate.complete(0);
      await tester.pump();
      await tester.pump();
      expect(gate.calls, [(_mini(1), _thumb), (_mini(2), _thumb)]);

      gate.complete(1);
      await tester.pump();
      await tester.pump();
      expect(gate.calls, [
        (_mini(1), _thumb),
        (_mini(2), _thumb),
        (_big(1), _orig),
      ]);
    });

    testWidgets('si la miniatura de la visible falla igual sigue con lo '
        'demás', (tester) async {
      final gate = _Gate();
      await _pump(tester, [_news(1), _news(2)], gate.call);

      gate.pending[0].completeError(Exception('Sin red'));
      await tester.pump();
      await tester.pump();

      expect(gate.calls.last, (_mini(2), _thumb));
      expect(tester.takeException(), isNull);
    });

    testWidgets('al pasar de ancho a angosto se vuelve a precargar solo las '
        'miniaturas', (tester) async {
      final precache = _Instant();
      await _pump(tester, [_news(1), _news(2)], precache.call);
      expect(precache.calls.length, 4);
      precache.calls.clear();

      await _resize(tester, 390);

      expect(precache.calls, [(_mini(1), _thumb), (_mini(2), _thumb)]);
      expect(_shown(tester), [(_mini(1), _thumb)]);
    });

    testWidgets('al pasar de angosto a ancho se recalcula con los originales', (
      tester,
    ) async {
      final precache = _Instant();
      await _pump(tester, [_news(1), _news(2)], precache.call, width: 390);
      expect(precache.calls.length, 2);
      precache.calls.clear();

      await _resize(tester, 1000);

      expect(precache.calls, [
        (_mini(1), _thumb),
        (_mini(2), _thumb),
        (_big(1), _orig),
        (_big(2), _orig),
      ]);
      expect(_shown(tester), [(_mini(1), _thumb), (_big(1), _orig)]);
    });

    testWidgets('cambiar el ancho sin cruzar el umbral no vuelve a precargar', (
      tester,
    ) async {
      final precache = _Instant();
      await _pump(tester, [_news(1), _news(2)], precache.call);
      precache.calls.clear();

      await _resize(tester, 900);

      expect(precache.calls, isEmpty);
    });

    testWidgets('si llega la miniatura donde antes no había, se vuelve a '
        'precargar', (tester) async {
      final precache = _Instant();
      await _pump(
        tester,
        [_news(1, thumbnail: false)],
        precache.call,
        width: 390,
      );
      precache.calls.clear();

      await _pump(tester, [_news(1)], precache.call, width: 390);

      expect(precache.calls, [(_mini(1), _thumb)]);
    });
  });
}
