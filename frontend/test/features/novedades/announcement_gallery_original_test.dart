import 'dart:async';
import 'dart:ui' as ui;

import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/models/announcement_detail.dart';
import 'package:agenda_medica/features/novedades/widgets/announcement_gallery.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _mini = 'https://example.invalid/mini-7.jpg';
const _big = 'https://example.invalid/grande-7.png';
const _big2 = 'https://example.invalid/grande-8.png';

const _images = [
  AnnouncementImage(id: 7, order: 0, url: _big, thumbnailUrl: _mini),
  AnnouncementImage(
    id: 8,
    order: 1,
    url: _big2,
    thumbnailUrl: 'https://example.invalid/mini-8.jpg',
  ),
];

final List<String> _requested = [];
late ui.Image _image;

class _Source extends ImageProvider<_Source> {
  _Source(this.url);

  final String url;

  @override
  Future<_Source> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Source key, ImageDecoderCallback decode) {
    _requested.add(url);
    return OneFrameImageStreamCompleter(
      Future.value(ImageInfo(image: _image.clone())),
    );
  }

  @override
  bool operator ==(Object other) => other is _Source && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class _Precache {
  final calls = <(String, AnnouncementImageVariant)>[];

  Future<void> call(BuildContext context, ImageProvider provider) {
    final p = provider as AnnouncementImageProvider;
    calls.add((p.url, p.variant));
    return Future<void>.value();
  }
}

Future<void> _pump(WidgetTester tester, _Precache precache) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AnnouncementGallery(
            images: _images,
            onReload: () {},
            precache: precache.call,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() async => _image = await createTestImage());

  setUp(() {
    _requested.clear();
    announcementSourceBuilder = _Source.new;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  tearDown(() => announcementSourceBuilder = announcementImageSource);

  testWidgets('la galería pide siempre el original aunque haya miniatura', (
    tester,
  ) async {
    await _pump(tester, _Precache());

    expect(_requested, [_big]);
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as AnnouncementImageProvider;
    expect(provider.url, _big);
    expect(provider.variant, AnnouncementImageVariant.original);
  });

  testWidgets('la precarga de la galería es del original', (tester) async {
    final precache = _Precache();

    await _pump(tester, precache);

    expect(precache.calls, [(_big2, AnnouncementImageVariant.original)]);
  });

  testWidgets('si el carrusel ya cargó la miniatura de la misma imagen, el '
      'detalle no usa esa entrada de la caché', (tester) async {
    final done = Completer<void>();
    announcementImageProvider(
          imageId: 7,
          url: _mini,
          cacheWidth: kAnnouncementImageCacheWidth,
          variant: AnnouncementImageVariant.thumbnail,
        )
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener((_, _) => done.complete(), onError: (_, _) {}),
        );
    await tester.pump();
    await done.future;
    expect(_requested, [_mini]);

    await _pump(tester, _Precache());

    expect(_requested, [_mini, _big]);
  });
}
