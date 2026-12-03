import 'package:agenda_medica/features/novedades/models/admin_announcement_detail.dart';
import 'package:agenda_medica/features/novedades/models/announcement.dart';
import 'package:agenda_medica/features/novedades/models/announcement_detail.dart';
import 'package:flutter_test/flutter_test.dart';

const _original = 'https://ejemplo.org/grande.png';
const _mini = 'https://ejemplo.org/mini/grande.jpg';

Map<String, dynamic> _image(Map<String, dynamic> extra) => {
  'id': 7,
  'orden': 0,
  'url': _original,
  ...extra,
};

Map<String, dynamic> _card(Map<String, dynamic> cover) => {
  'id': 3,
  'titulo': 'Novedad',
  'publicadoEn': '2026-11-01T12:00:00Z',
  'imagenPortada': {'id': 7, 'orden': 0, 'url': _original, ...cover},
};

/// Los valores que se leen como "sin miniatura": ausente es el caso aparte.
final Map<String, Object?> _invalid = {
  'null': null,
  'vacía': '',
  'en blanco': '   ',
  'sin esquema http(s)': 'ftp://ejemplo.org/mini.jpg',
  'sin host': 'https:///mini.jpg',
  'ruta suelta': '/mini/grande.jpg',
  'un número': 42,
  'un booleano': true,
};

void main() {
  group('AnnouncementImage', () {
    test('lee urlMiniatura válida y displayUrl la devuelve', () {
      final image = AnnouncementImage.fromJson(_image({'urlMiniatura': _mini}));

      expect(image.thumbnailUrl, _mini);
      expect(image.displayUrl, _mini);
      expect(image.url, _original);
    });

    test('urlMiniatura ausente: sin miniatura y displayUrl es el original', () {
      final image = AnnouncementImage.fromJson(_image({}));

      expect(image.thumbnailUrl, isNull);
      expect(image.displayUrl, _original);
    });

    for (final entry in _invalid.entries) {
      test('urlMiniatura ${entry.key}: se lee como null sin error', () {
        final image = AnnouncementImage.fromJson(
          _image({'urlMiniatura': entry.value}),
        );

        expect(image.thumbnailUrl, isNull);
        expect(image.displayUrl, _original);
        expect(image.id, 7);
      });
    }

    test('una miniatura inválida no invalida el resto de la imagen', () {
      final image = AnnouncementImage.fromJson(
        _image({'urlMiniatura': 42, 'id': 9, 'orden': 3}),
      );

      expect(image.id, 9);
      expect(image.order, 3);
    });

    test('url sigue siendo obligatoria y validada', () {
      expect(
        () => AnnouncementImage.fromJson({
          'id': 1,
          'orden': 0,
          'url': 'ftp://x',
          'urlMiniatura': _mini,
        }),
        throwsFormatException,
      );
    });

    test('displayUrl nunca devuelve un valor en blanco', () {
      const image = AnnouncementImage(
        id: 1,
        order: 0,
        url: _original,
        thumbnailUrl: '   ',
      );

      expect(image.displayUrl, _original);
    });

    test('sin thumbnailUrl en el constructor, es null', () {
      const image = AnnouncementImage(id: 1, order: 0, url: _original);

      expect(image.thumbnailUrl, isNull);
    });
  });

  group('Announcement (portada)', () {
    test('lee imagenPortada.urlMiniatura y coverDisplayUrl la devuelve', () {
      final card = Announcement.fromJson(_card({'urlMiniatura': _mini}));

      expect(card.coverThumbnailUrl, _mini);
      expect(card.coverDisplayUrl, _mini);
      expect(card.coverUrl, _original);
      expect(card.coverImageId, 7);
    });

    test('ausente: coverDisplayUrl es el original', () {
      final card = Announcement.fromJson(_card({}));

      expect(card.coverThumbnailUrl, isNull);
      expect(card.coverDisplayUrl, _original);
    });

    for (final entry in _invalid.entries) {
      test('urlMiniatura ${entry.key}: se lee como null sin error', () {
        final card = Announcement.fromJson(
          _card({'urlMiniatura': entry.value}),
        );

        expect(card.coverThumbnailUrl, isNull);
        expect(card.coverDisplayUrl, _original);
        expect(card.coverUrl, _original);
      });
    }

    test('sin portada no hay miniatura ni URL para mostrar', () {
      final card = Announcement.fromJson({
        'id': 3,
        'publicadoEn': '2026-11-01T12:00:00Z',
        'imagenPortada': null,
      });

      expect(card.coverThumbnailUrl, isNull);
      expect(card.coverDisplayUrl, isNull);
    });

    test('la portada sin url sigue siendo un error', () {
      expect(
        () => Announcement.fromJson(_card({'url': '', 'urlMiniatura': _mini})),
        throwsFormatException,
      );
    });

    test('fromDetail copia la miniatura de la imagen de menor orden', () {
      final detail = AnnouncementDetail(
        id: 5,
        publishedAt: DateTime.utc(2026, 11, 1),
        images: const [
          AnnouncementImage(
            id: 20,
            order: 2,
            url: 'https://ejemplo.org/c.png',
            thumbnailUrl: 'https://ejemplo.org/mini/c.jpg',
          ),
          AnnouncementImage(
            id: 10,
            order: 0,
            url: _original,
            thumbnailUrl: _mini,
          ),
        ],
      );

      final card = Announcement.fromDetail(detail);

      expect(card.coverImageId, 10);
      expect(card.coverUrl, _original);
      expect(card.coverThumbnailUrl, _mini);
    });

    test('fromDetail con una portada sin miniatura la deja en null', () {
      final detail = AnnouncementDetail(
        id: 5,
        publishedAt: DateTime.utc(2026, 11, 1),
        images: const [AnnouncementImage(id: 10, order: 0, url: _original)],
      );

      expect(Announcement.fromDetail(detail).coverThumbnailUrl, isNull);
    });
  });

  group('detalle', () {
    test('AnnouncementDetail lee la miniatura de cada imagen', () {
      final detail = AnnouncementDetail.fromJson({
        'id': 5,
        'publicadoEn': '2026-11-01T12:00:00Z',
        'imagenes': [
          _image({'urlMiniatura': _mini}),
          _image({'id': 8, 'orden': 1, 'urlMiniatura': null}),
        ],
      });

      expect(detail.images[0].thumbnailUrl, _mini);
      expect(detail.images[1].thumbnailUrl, isNull);
    });

    test('AdminAnnouncementDetail también la lee', () {
      final detail = AdminAnnouncementDetail.fromJson({
        'id': 5,
        'publicadoEn': '2026-11-01T12:00:00Z',
        'estado': 'VIGENTE',
        'imagenes': [
          _image({'urlMiniatura': _mini}),
        ],
      });

      expect(detail.images.single.thumbnailUrl, _mini);
      expect(detail.images.single.displayUrl, _mini);
    });
  });
}
