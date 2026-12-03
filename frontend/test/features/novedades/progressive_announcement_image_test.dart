import 'dart:async';
import 'dart:ui' as ui;

import 'package:agenda_medica/features/novedades/announcement_cover_layers.dart';
import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/widgets/progressive_announcement_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _mini = 'https://example.invalid/mini.jpg';
const _big = 'https://example.invalid/grande.png';

/// Controla cuándo termina (o falla) cada descarga, sin red.
class _Sources {
  final gates = <String, Completer<void>>{};
  final failing = <String>{};
  final requested = <String>[];

  Completer<void> gate(String url) =>
      gates.putIfAbsent(url, () => Completer<void>());

  void arrive(String url) => gate(url).complete();

  ImageProvider<Object> build(String url) => _Source(url, this);
}

class _Source extends ImageProvider<_Source> {
  _Source(this.url, this.sources);

  final String url;
  final _Sources sources;

  @override
  Future<_Source> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Source key, ImageDecoderCallback decode) {
    sources.requested.add(url);
    if (sources.failing.contains(url)) {
      return OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(Exception('Sin red')),
      );
    }
    // Sin decodificar nada: la imagen ya está lista y solo se espera la
    // compuerta, así que todo corre con los microtasks de la prueba.
    return OneFrameImageStreamCompleter(
      sources.gate(url).future.then((_) => ImageInfo(image: _image.clone())),
    );
  }

  @override
  bool operator ==(Object other) => other is _Source && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

late _Sources _sources;
late ui.Image _image;

const _twoLayers = [
  CoverLayer(_mini, AnnouncementImageVariant.thumbnail),
  CoverLayer(_big, AnnouncementImageVariant.original),
];

Future<void> _pump(
  WidgetTester tester, {
  List<CoverLayer> layers = _twoLayers,
  int imageId = 100,
  bool disableAnimations = false,
  String? semanticLabel,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: Center(
        child: SizedBox(
          width: 300,
          height: 200,
          child: ProgressiveAnnouncementImage(
            imageId: imageId,
            layers: layers,
            cacheWidth: kAnnouncementImageCacheWidth,
            fit: BoxFit.cover,
            semanticLabel: semanticLabel,
            placeholder: (_) => const ColoredBox(
              key: Key('placeholder'),
              color: Colors.blueGrey,
            ),
            error: (_) =>
                const ColoredBox(key: Key('error'), color: Colors.redAccent),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder _imageOf(AnnouncementImageVariant variant) => find.byWidgetPredicate(
  (widget) =>
      widget is Image &&
      widget.image is AnnouncementImageProvider &&
      (widget.image as AnnouncementImageProvider).variant == variant,
);

Finder get _fade => find.byKey(const Key('progressive-original-fade'));

double _opacity(WidgetTester tester) =>
    tester.widget<FadeTransition>(_fade).opacity.value;

Future<void> _arrive(WidgetTester tester, String url) async {
  _sources.arrive(url);
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() async => _image = await createTestImage());

  setUp(() {
    _sources = _Sources();
    announcementSourceBuilder = _sources.build;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  tearDown(() => announcementSourceBuilder = announcementImageSource);

  group('dos capas', () {
    testWidgets('pide la miniatura y el original, cada uno una vez', (
      tester,
    ) async {
      await _pump(tester);

      expect(_sources.requested.toSet(), {_mini, _big});
      expect(_imageOf(AnnouncementImageVariant.thumbnail), findsOneWidget);
      expect(_imageOf(AnnouncementImageVariant.original), findsOneWidget);
    });

    testWidgets('mientras el original no llegó se ve la miniatura y la capa '
        'de arriba es transparente', (tester) async {
      await _pump(tester);
      await _arrive(tester, _mini);

      expect(_fade, findsNothing);
      expect(find.byKey(const Key('placeholder')), findsNothing);
      expect(find.byKey(const Key('error')), findsNothing);
      final bottom = tester.widget<Image>(
        _imageOf(AnnouncementImageVariant.thumbnail),
      );
      expect(bottom.image, isA<AnnouncementImageProvider>());
    });

    testWidgets('cuando llega el original aparece con un fundido', (
      tester,
    ) async {
      await _pump(tester);
      await _arrive(tester, _mini);

      await _arrive(tester, _big);
      expect(_fade, findsOneWidget);
      expect(_opacity(tester), lessThan(0.5));

      await tester.pump(const Duration(milliseconds: 100));
      expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));

      await tester.pump(const Duration(milliseconds: 300));
      expect(_opacity(tester), 1);
    });

    testWidgets('si el original ya estaba en la caché aparece sin fundido', (
      tester,
    ) async {
      _sources.arrive(_big);
      final completed = Completer<void>();
      final stream = announcementImageProvider(
        imageId: 100,
        url: _big,
        cacheWidth: kAnnouncementImageCacheWidth,
      ).resolve(ImageConfiguration.empty);
      stream.addListener(
        ImageStreamListener((_, _) => completed.complete(), onError: (_, _) {}),
      );
      await tester.pump();
      await completed.future;

      await _pump(tester);
      await tester.pump();
      await tester.pump();

      expect(_fade, findsNothing);
      final top = tester.widget<Image>(
        _imageOf(AnnouncementImageVariant.original),
      );
      expect(top.excludeFromSemantics, isTrue);
    });

    testWidgets('si el original falla se sigue viendo la miniatura y no '
        'aparece ningún error encima', (tester) async {
      _sources.failing.add(_big);
      await _pump(tester);
      await _arrive(tester, _mini);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('error')), findsNothing);
      expect(find.byKey(const Key('placeholder')), findsNothing);
      expect(_fade, findsNothing);
      expect(_imageOf(AnnouncementImageVariant.thumbnail), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('si la miniatura falla y el original carga, se ve el '
        'original', (tester) async {
      _sources.failing.add(_mini);
      await _pump(tester);
      await tester.pump();
      expect(find.byKey(const Key('error')), findsOneWidget);

      await _arrive(tester, _big);
      await tester.pump(const Duration(milliseconds: 400));

      expect(_fade, findsOneWidget);
      expect(_opacity(tester), 1);
    });

    testWidgets('con disableAnimations el original aparece sin fundido', (
      tester,
    ) async {
      await _pump(tester, disableAnimations: true);
      await _arrive(tester, _mini);

      await _arrive(tester, _big);

      expect(_fade, findsNothing);
      expect(_imageOf(AnnouncementImageVariant.original), findsOneWidget);
    });

    testWidgets('las dos capas ocupan lo mismo, sin saltos de layout', (
      tester,
    ) async {
      await _pump(tester);
      await _arrive(tester, _mini);
      await _arrive(tester, _big);
      await tester.pump(const Duration(milliseconds: 400));

      final bottom = tester.getRect(
        _imageOf(AnnouncementImageVariant.thumbnail),
      );
      final top = tester.getRect(_imageOf(AnnouncementImageVariant.original));
      expect(top, bottom);
      expect(bottom.size, const Size(300, 200));
    });
  });

  group('semántica', () {
    testWidgets('un solo nodo con la etiqueta y la capa de arriba excluida', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, semanticLabel: 'Portada de la novedad');
      await _arrive(tester, _mini);
      await _arrive(tester, _big);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.bySemanticsLabel('Portada de la novedad'), findsOneWidget);
      final top = tester.widget<Image>(
        _imageOf(AnnouncementImageVariant.original),
      );
      expect(top.excludeFromSemantics, isTrue);
      handle.dispose();
    });

    testWidgets('sin etiqueta, ninguna de las dos capas se lee', (
      tester,
    ) async {
      await _pump(tester);

      for (final variant in AnnouncementImageVariant.values) {
        expect(
          tester.widget<Image>(_imageOf(variant)).excludeFromSemantics,
          isTrue,
        );
      }
    });
  });

  group('una sola capa', () {
    testWidgets('con una capa se ve una sola imagen, como antes', (
      tester,
    ) async {
      await _pump(
        tester,
        layers: const [CoverLayer(_big, AnnouncementImageVariant.original)],
      );

      expect(find.byType(Image), findsOneWidget);
      expect(_sources.requested, [_big]);
      expect(find.byKey(const Key('error')), findsNothing);
    });

    testWidgets('con una capa y el error de la descarga, muestra el error', (
      tester,
    ) async {
      _sources.failing.add(_big);

      await _pump(
        tester,
        layers: const [CoverLayer(_big, AnnouncementImageVariant.original)],
      );
      await tester.pump();

      expect(find.byKey(const Key('error')), findsOneWidget);
    });
  });
}
