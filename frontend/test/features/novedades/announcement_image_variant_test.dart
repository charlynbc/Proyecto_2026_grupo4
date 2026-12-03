import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/widgets/announcement_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Un PNG de 1x1 píxel.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _Network {
  int requests = 0;
}

class _FakeSource extends ImageProvider<_FakeSource> {
  _FakeSource(this.url, this.network);

  final String url;
  final _Network network;

  @override
  Future<_FakeSource> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_FakeSource key, ImageDecoderCallback decode) {
    network.requests++;
    return MultiFrameImageStreamCompleter(
      codec: ui.ImmutableBuffer.fromUint8List(_png).then(decode),
      scale: 1,
    );
  }

  @override
  bool operator ==(Object other) => other is _FakeSource && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

AnnouncementImageProvider _provider(
  int imageId,
  String url,
  _Network network, {
  AnnouncementImageVariant? variant,
}) => variant == null
    ? AnnouncementImageProvider(
        imageId: imageId,
        url: url,
        cacheWidth: 1280,
        sourceBuilder: (url) => _FakeSource(url, network),
      )
    : AnnouncementImageProvider(
        imageId: imageId,
        url: url,
        cacheWidth: 1280,
        variant: variant,
        sourceBuilder: (url) => _FakeSource(url, network),
      );

Future<ImageInfo> _load(ImageProvider provider) {
  final completer = Completer<ImageInfo>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!completer.isCompleted) completer.complete(info);
      stream.removeListener(listener);
    },
    onError: (error, stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return completer.future;
}

/// Un data: con los bytes 1, 2, 3, 250.
const _dataUrl = 'data:image/png;base64,AQID+g==';

void main() {
  setUp(() => PaintingBinding.instance.imageCache.clear());

  group('variante en la clave', () {
    test('el valor por defecto es original', () {
      final provider = _provider(5, 'https://example.invalid/a', _Network());

      expect(provider.variant, AnnouncementImageVariant.original);
    });

    test('mismo id y ancho con distinta variante no son iguales', () {
      final network = _Network();
      final original = _provider(5, 'https://example.invalid/a', network);
      final thumbnail = _provider(
        5,
        'https://example.invalid/a',
        network,
        variant: AnnouncementImageVariant.thumbnail,
      );

      expect(original == thumbnail, isFalse);
      expect(original.hashCode == thumbnail.hashCode, isFalse);
    });

    test('con la misma variante son iguales aunque cambie la URL', () {
      final network = _Network();
      final a = _provider(
        5,
        'https://example.invalid/a?firma=1',
        network,
        variant: AnnouncementImageVariant.thumbnail,
      );
      final b = _provider(
        5,
        'https://example.invalid/a?firma=2',
        network,
        variant: AnnouncementImageVariant.thumbnail,
      );

      expect(a == b, isTrue);
      expect(a.hashCode, b.hashCode);
    });

    test('las claves resueltas también distinguen la variante', () async {
      final network = _Network();
      const config = ImageConfiguration.empty;
      final original = await _provider(
        5,
        'https://example.invalid/a',
        network,
      ).obtainKey(config);
      final thumbnail = await _provider(
        5,
        'https://example.invalid/a',
        network,
        variant: AnnouncementImageVariant.thumbnail,
      ).obtainKey(config);

      expect(original == thumbnail, isFalse);
      expect(original.hashCode == thumbnail.hashCode, isFalse);
      expect(original.variant, AnnouncementImageVariant.original);
      expect(thumbnail.variant, AnnouncementImageVariant.thumbnail);
    });

    test('toString nombra la variante', () {
      final text = _provider(
        5,
        'https://example.invalid/a',
        _Network(),
        variant: AnnouncementImageVariant.thumbnail,
      ).toString();

      expect(text, contains('thumbnail'));
    });

    test('la caché no mezcla la miniatura con el original de la misma '
        'imagen', () async {
      final network = _Network();

      // Cada prueba usa sus propios ids: la caché global conserva las
      // imágenes vivas entre pruebas.
      await _load(
        _provider(
          51,
          'https://example.invalid/mini',
          network,
          variant: AnnouncementImageVariant.thumbnail,
        ),
      );
      await _load(_provider(51, 'https://example.invalid/grande', network));

      expect(network.requests, 2);
    });

    test('la misma variante se baja una sola vez', () async {
      final network = _Network();

      await _load(_provider(61, 'https://example.invalid/a', network));
      await _load(_provider(61, 'https://example.invalid/a?firma=2', network));

      expect(network.requests, 1);
    });
  });

  group('la fábrica y el widget pasan la variante', () {
    test('announcementImageProvider usa original por defecto', () {
      final provider = announcementImageProvider(
        imageId: 5,
        url: 'https://example.invalid/a',
        cacheWidth: 1280,
      ) as AnnouncementImageProvider;

      expect(provider.variant, AnnouncementImageVariant.original);
    });

    test('announcementImageProvider pasa thumbnail', () {
      final provider = announcementImageProvider(
        imageId: 5,
        url: 'https://example.invalid/a',
        cacheWidth: 1280,
        variant: AnnouncementImageVariant.thumbnail,
      ) as AnnouncementImageProvider;

      expect(provider.variant, AnnouncementImageVariant.thumbnail);
    });

    testWidgets('AnnouncementNetworkImage pasa la variante al proveedor', (
      tester,
    ) async {
      Future<AnnouncementImageProvider> providerOf(
        AnnouncementImageVariant? variant,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: variant == null
                ? AnnouncementNetworkImage(
                    imageId: 5,
                    url: 'https://example.invalid/a',
                    cacheWidth: 1280,
                    placeholder: (_) => const SizedBox.shrink(),
                    error: (_) => const SizedBox.shrink(),
                  )
                : AnnouncementNetworkImage(
                    imageId: 5,
                    url: 'https://example.invalid/a',
                    cacheWidth: 1280,
                    variant: variant,
                    placeholder: (_) => const SizedBox.shrink(),
                    error: (_) => const SizedBox.shrink(),
                  ),
          ),
        );
        return tester.widget<Image>(find.byType(Image)).image
            as AnnouncementImageProvider;
      }

      expect(
        (await providerOf(null)).variant,
        AnnouncementImageVariant.original,
      );
      expect(
        (await providerOf(AnnouncementImageVariant.thumbnail)).variant,
        AnnouncementImageVariant.thumbnail,
      );
    });
  });

  group('URLs data:', () {
    test('la fuente de una URL data: son sus bytes, sin red', () {
      final source = announcementImageSource(_dataUrl);

      expect(source, isA<MemoryImage>());
      expect((source as MemoryImage).bytes, [1, 2, 3, 250]);
    });

    test('la fuente de una URL https sigue siendo la red', () {
      final source = announcementImageSource('https://example.invalid/a.png');

      expect(source, isA<NetworkImage>());
      expect((source as NetworkImage).url, 'https://example.invalid/a.png');
    });

    test('la fuente de una URL http sigue siendo la red', () {
      expect(
        announcementImageSource('http://example.invalid/a.png'),
        isA<NetworkImage>(),
      );
    });

    test('el proveedor con id usa MemoryImage para data:', () async {
      final key = await AnnouncementImageProvider(
        imageId: 1,
        url: _dataUrl,
        cacheWidth: 1280,
      ).obtainKey(ImageConfiguration.empty);

      expect(key.source, isA<MemoryImage>());
    });

    test('el proveedor con id usa la red para https', () async {
      final key = await const AnnouncementImageProvider(
        imageId: 1,
        url: 'https://example.invalid/a.png',
        cacheWidth: 1280,
      ).obtainKey(ImageConfiguration.empty);

      expect(key.source, isA<NetworkImage>());
    });

    test('sin id y sin ancho, data: da el MemoryImage directo', () {
      final provider = announcementImageProvider(
        imageId: null,
        url: _dataUrl,
        cacheWidth: null,
      );

      expect(provider, isA<MemoryImage>());
    });

    test('sin id y con ancho, data: va envuelto en ResizeImage', () {
      final provider = announcementImageProvider(
        imageId: null,
        url: _dataUrl,
        cacheWidth: 1280,
      );

      expect(provider, isA<ResizeImage>());
      expect((provider as ResizeImage).imageProvider, isA<MemoryImage>());
    });
  });
}
