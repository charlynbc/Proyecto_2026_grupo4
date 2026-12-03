import 'announcement_detail.dart';

/// Tarjeta de GET /api/anuncios (contrato #66), sin cargar el detalle.
class Announcement {
  const Announcement({
    required this.id,
    required this.publishedAt,
    this.title,
    this.summary,
    this.coverUrl,
    this.coverImageId,
    this.coverThumbnailUrl,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    if (id <= 0) throw const FormatException('Identificador inválido');
    final cover = json['imagenPortada'] as Map<String, dynamic>?;
    final url = cover?['url'] as String?;
    if (cover != null && (url == null || url.trim().isEmpty)) {
      throw const FormatException('Portada incompleta');
    }
    return Announcement(
      id: id,
      title: json['titulo'] as String?,
      summary: json['resumen'] as String?,
      publishedAt: DateTime.parse(json['publicadoEn'] as String),
      coverUrl: url,
      coverImageId: cover?['id'] as int?,
      coverThumbnailUrl: readThumbnailUrl(cover?['urlMiniatura']),
    );
  }

  /// La tarjeta de un detalle (el carrusel trae detalles, no tarjetas). La
  /// portada es la primera imagen por `orden`; sin imágenes, no hay portada.
  factory Announcement.fromDetail(AnnouncementDetail detail) {
    AnnouncementImage? cover;
    for (final image in detail.images) {
      if (cover == null || image.order < cover.order) cover = image;
    }
    return Announcement(
      id: detail.id,
      title: detail.title,
      summary: detail.summary,
      publishedAt: detail.publishedAt,
      coverUrl: cover?.url,
      coverImageId: cover?.id,
      coverThumbnailUrl: cover?.thumbnailUrl,
    );
  }

  final int id;
  final String? title;
  final String? summary;
  final DateTime publishedAt;
  final String? coverUrl;

  /// La miniatura de la portada (`imagenPortada.urlMiniatura`), o `null`.
  final String? coverThumbnailUrl;

  /// La URL de la portada donde alcanza la miniatura: ella si hay, y si no el
  /// original. `null` sin portada. Nunca un valor en blanco.
  String? get coverDisplayUrl =>
      coverThumbnailUrl != null && coverThumbnailUrl!.trim().isNotEmpty
      ? coverThumbnailUrl
      : coverUrl;

  /// El id de la imagen de portada (`imagenPortada.id`): clave de la caché de
  /// imágenes, que no cambia aunque el enlace firmado sí.
  final int? coverImageId;

  String get displayTitle => title == null || title!.trim().isEmpty
      ? 'Novedad de la mutualista'
      : title!.trim();
}
