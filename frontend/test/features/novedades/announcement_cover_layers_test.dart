import 'package:agenda_medica/features/home/widgets/announcements_carousel.dart';
import 'package:agenda_medica/features/novedades/announcement_cover_layers.dart';
import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/models/announcement.dart';
import 'package:flutter_test/flutter_test.dart';

const _original = 'https://example.invalid/grande.png';
const _mini = 'https://example.invalid/mini.jpg';

Announcement _news({String? cover = _original, String? mini}) => Announcement(
  id: 1,
  publishedAt: DateTime.utc(2026, 11, 1),
  coverUrl: cover,
  coverImageId: cover == null ? null : 101,
  coverThumbnailUrl: mini,
);

void main() {
  group('el umbral', () {
    test('es de 720 dp', () {
      expect(kCarouselOriginalMinWidth, 720);
    });

    test('719 dp es angosto y 720 dp es ancho', () {
      expect(isWideCarousel(719), isFalse);
      expect(isWideCarousel(719.9), isFalse);
      expect(isWideCarousel(720), isTrue);
      expect(isWideCarousel(1000), isTrue);
    });
  });

  group('capas de la portada', () {
    test('angosto con miniatura: una capa, la miniatura', () {
      final layers = coverLayersFor(_news(mini: _mini), wide: false);

      expect(layers, [
        const CoverLayer(_mini, AnnouncementImageVariant.thumbnail),
      ]);
    });

    test('ancho con miniatura: miniatura abajo y original arriba', () {
      final layers = coverLayersFor(_news(mini: _mini), wide: true);

      expect(layers, [
        const CoverLayer(_mini, AnnouncementImageVariant.thumbnail),
        const CoverLayer(_original, AnnouncementImageVariant.original),
      ]);
    });

    for (final wide in [false, true]) {
      test('sin miniatura con wide=$wide: una capa, el original', () {
        final layers = coverLayersFor(_news(), wide: wide);

        expect(layers, [
          const CoverLayer(_original, AnnouncementImageVariant.original),
        ]);
      });
    }

    test('el fallback al original lleva la variante original', () {
      final layers = coverLayersFor(_news(), wide: false);

      expect(layers.single.variant, AnnouncementImageVariant.original);
    });

    test('una miniatura igual al original cuenta como sin miniatura', () {
      final layers = coverLayersFor(_news(mini: _original), wide: true);

      expect(layers, [
        const CoverLayer(_original, AnnouncementImageVariant.original),
      ]);
    });

    test('una miniatura en blanco cuenta como sin miniatura', () {
      final layers = coverLayersFor(_news(mini: '  '), wide: true);

      expect(layers, [
        const CoverLayer(_original, AnnouncementImageVariant.original),
      ]);
    });

    for (final wide in [false, true]) {
      test('sin portada no hay capas (wide=$wide)', () {
        expect(coverLayersFor(_news(cover: null), wide: wide), isEmpty);
      });
    }

    test('dos capas con la misma URL y variante son iguales', () {
      expect(
        const CoverLayer(_mini, AnnouncementImageVariant.thumbnail) ==
            const CoverLayer(_mini, AnnouncementImageVariant.thumbnail),
        isTrue,
      );
      expect(
        const CoverLayer(_mini, AnnouncementImageVariant.thumbnail) ==
            const CoverLayer(_mini, AnnouncementImageVariant.original),
        isFalse,
      );
    });
  });
}
