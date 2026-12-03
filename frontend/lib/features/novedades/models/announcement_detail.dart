/// Lee `urlMiniatura` con tolerancia: es opcional, así que ausente, `null`,
/// algo que no es texto, vacío, en blanco o que no es una URL http(s) con host
/// se lee como `null` (se usa el original) y nunca invalida la novedad.
String? readThumbnailUrl(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  final uri = Uri.tryParse(text);
  if (text.isEmpty ||
      uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      !['https', 'http'].contains(uri.scheme)) {
    return null;
  }
  return text;
}

class AnnouncementImage {
  const AnnouncementImage({
    required this.id,
    required this.order,
    required this.url,
    this.thumbnailUrl,
  });

  factory AnnouncementImage.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    final order = json['orden'] as int;
    final url = json['url'] as String;
    final uri = Uri.tryParse(url);
    if (id <= 0 ||
        order < 0 ||
        uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        !['https', 'http'].contains(uri.scheme)) {
      throw const FormatException('Imagen inválida');
    }
    return AnnouncementImage(
      id: id,
      order: order,
      url: url,
      thumbnailUrl: readThumbnailUrl(json['urlMiniatura']),
    );
  }

  final int id;
  final int order;
  final String url;

  /// La copia reducida (`urlMiniatura`), o `null` si no viene o falló su firma.
  final String? thumbnailUrl;

  /// Lo que se muestra donde alcanza la miniatura: ella si hay, y si no el
  /// original. Nunca un valor en blanco.
  String get displayUrl =>
      thumbnailUrl != null && thumbnailUrl!.trim().isNotEmpty
      ? thumbnailUrl!
      : url;
}

/// Respuesta de GET /api/anuncios/{id} (#67). No completa contenido ausente.
class AnnouncementDetail {
  const AnnouncementDetail({
    required this.id,
    required this.publishedAt,
    this.title,
    this.summary,
    this.text,
    this.images = const [],
  });

  factory AnnouncementDetail.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    if (id <= 0) throw const FormatException('Identificador inválido');
    return AnnouncementDetail(
      id: id,
      title: json['titulo'] as String?,
      summary: json['resumen'] as String?,
      text: json['texto'] as String?,
      publishedAt: DateTime.parse(json['publicadoEn'] as String),
      images: List.unmodifiable([
        for (final image in json['imagenes'] as List)
          AnnouncementImage.fromJson(image as Map<String, dynamic>),
      ]),
    );
  }

  final int id;
  final DateTime publishedAt;
  final String? title;
  final String? summary;
  final String? text;
  final List<AnnouncementImage> images;
}
