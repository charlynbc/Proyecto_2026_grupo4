import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:agenda_medica/features/novedades/repositories/fake_announcements_repository.dart';
import 'package:agenda_medica/features/novedades/repositories/fake_cover_images.dart';
import 'package:flutter_test/flutter_test.dart';

/// El primer píxel de la imagen de [dataUrl], como [r, g, b, a], y su ancho y
/// alto.
Future<(List<int>, int, int)> _decode(
  WidgetTester tester,
  String dataUrl,
) async {
  final bytes = Uri.parse(dataUrl).data!.contentAsBytes();
  return (await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final data = (await frame.image.toByteData())!;
    return (
      [for (var i = 0; i < 4; i++) data.getUint8(i)],
      frame.image.width,
      frame.image.height,
    );
  }))!;
}

void main() {
  group('PNG de color sólido', () {
    test('es una URL data: de tipo image/png en base64', () {
      final url = solidColorPngDataUrl(0, 90, 200);

      expect(url.startsWith('data:image/png;base64,'), isTrue);
      expect(Uri.parse(url).data!.mimeType, 'image/png');
    });

    test('empieza con la firma de PNG', () {
      final bytes = solidColorPng(0, 90, 200);

      expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
    });

    testWidgets('se decodifica a 8x8 del color pedido', (tester) async {
      final (pixel, width, height) = await _decode(
        tester,
        solidColorPngDataUrl(0, 90, 200),
      );

      expect([width, height], [8, 8]);
      expect(pixel, [0, 90, 200, 255]);
    });

    testWidgets('otro color sale con su propio valor', (tester) async {
      final (pixel, _, _) = await _decode(
        tester,
        solidColorPngDataUrl(255, 140, 0),
      );

      expect(pixel, [255, 140, 0, 255]);
    });

    test('es del tamaño pedido y se puede cambiar', () {
      expect(solidColorPng(1, 2, 3, size: 16), isA<Uint8List>());
      expect(solidColorPng(1, 2, 3, size: 16).length, greaterThan(100));
    });
  });

  group('datos de prueba por defecto', () {
    test('el carrusel de socio tiene tres novedades, en este orden', () async {
      final items = await FakeAnnouncementsRepository().carousel();

      expect([for (final item in items) item.id], [1, 4, 5]);
    });

    test('la novedad vigente de siempre sigue sin imágenes', () async {
      final repository = FakeAnnouncementsRepository();
      final detail = await repository.detail(1);

      expect(detail.title, 'Información de la mutualista');
      expect(detail.images, isEmpty);
      final first = (await repository.carousel()).first;
      expect(first.coverUrl, isNull);
    });

    test('la novedad 4 tiene miniatura distinta del original', () async {
      final detail = await FakeAnnouncementsRepository().detail(4);

      final image = detail.images.single;
      expect(image.id, 4);
      expect(image.order, 0);
      expect(image.url, solidColorPngDataUrl(255, 140, 0));
      expect(image.thumbnailUrl, solidColorPngDataUrl(0, 90, 200));
      expect(image.thumbnailUrl, isNot(image.url));
    });

    test('la novedad 5 tiene solo el original', () async {
      final detail = await FakeAnnouncementsRepository().detail(5);

      final image = detail.images.single;
      expect(image.id, 5);
      expect(image.url, solidColorPngDataUrl(40, 170, 70));
      expect(image.thumbnailUrl, isNull);
    });

    test(
      'las portadas del carrusel traen la miniatura de la 4 y no la 5',
      () async {
        final items = await FakeAnnouncementsRepository().carousel();

        expect(items[1].coverThumbnailUrl, solidColorPngDataUrl(0, 90, 200));
        expect(items[1].coverDisplayUrl, solidColorPngDataUrl(0, 90, 200));
        expect(items[2].coverThumbnailUrl, isNull);
        expect(items[2].coverDisplayUrl, solidColorPngDataUrl(40, 170, 70));
      },
    );

    test('las imágenes de los datos de prueba tienen ids únicos', () async {
      final repository = FakeAnnouncementsRepository();
      final ids = <int>[];
      for (final id in [2, 3, 4, 5]) {
        final detail = (await repository.adminDetail(id)).images;
        ids.addAll(detail.map((image) => image.id));
      }

      expect(ids, [2, 3, 4, 5]);
      expect(ids.toSet().length, 4);
    });

    test(
      'la Cartelera lista las tres vigentes y no las fuera de vigencia',
      () async {
        final page = await FakeAnnouncementsRepository().list();

        expect([for (final item in page.items) item.id], [4, 5, 1]);
        expect(page.total, 3);
      },
    );

    test('la programada y la vencida siguen igual en administración', () async {
      final list = await FakeAnnouncementsRepository().adminList();

      expect(list.map((item) => item.id).toSet(), {1, 2, 3, 4, 5});
    });

    test('los textos van en español, con tildes y sin "CI"', () async {
      final repository = FakeAnnouncementsRepository();
      for (final id in [4, 5]) {
        final detail = await repository.detail(id);
        final text = '${detail.title} ${detail.summary} ${detail.text}';
        expect(text.contains(RegExp(r'\bCI\b')), isFalse);
        expect(text.contains(RegExp(r'[áéíóúñ]')), isTrue);
      }
    });
  });
}
