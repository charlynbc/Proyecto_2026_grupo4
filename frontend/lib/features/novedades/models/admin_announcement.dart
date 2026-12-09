import 'announcement_detail.dart' show readThumbnailUrl;

/// El estado de una novedad según su vigencia, como lo calcula el servidor.
enum AnnouncementStatus {
  scheduled('PROGRAMADO', 'Programado'),
  active('VIGENTE', 'Vigente'),
  expired('VENCIDO', 'Vencido');

  const AnnouncementStatus(this.apiValue, this.label);

  /// El valor que manda el servidor en `estado`.
  final String apiValue;

  /// El texto que se muestra: el estado no depende solo del color.
  final String label;

  static AnnouncementStatus fromApi(Object? value) {
    for (final status in values) {
      if (status.apiValue == value) return status;
    }
    throw FormatException('Estado inválido: $value');
  }
}

/// Una fila de GET /api/admin/anuncios: la novedad con su vigencia, su estado y
/// su posición en el carrusel del Inicio.
class AdminAnnouncement {
  const AdminAnnouncement({
    required this.id,
    required this.publishedAt,
    required this.status,
    this.title,
    this.visibleFrom,
    this.visibleUntil,
    this.position,
    this.coverImageId,
    this.coverThumbnailUrl,
  });

  factory AdminAnnouncement.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    if (id <= 0) throw const FormatException('Identificador inválido');
    final position = json['posicion'] as int?;
    if (position != null && (position < 1 || position > maxCarouselSlots)) {
      throw const FormatException('Posición inválida');
    }
    // La portada es opcional: ausente o null es una novedad sin imágenes.
    final cover = json['imagenPortada'] as Map<String, dynamic>?;
    DateTime? parseOptional(Object? value) =>
        value == null ? null : DateTime.parse(value as String);
    return AdminAnnouncement(
      id: id,
      title: json['titulo'] as String?,
      publishedAt: DateTime.parse(json['publicadoEn'] as String),
      visibleFrom: parseOptional(json['vigenteDesde']),
      visibleUntil: parseOptional(json['vigenteHasta']),
      status: AnnouncementStatus.fromApi(json['estado']),
      position: position,
      coverImageId: cover?['id'] as int?,
      coverThumbnailUrl: readThumbnailUrl(cover?['urlMiniatura']),
    );
  }

  /// Cuántas novedades entran en el carrusel.
  static const maxCarouselSlots = 5;

  final int id;
  final String? title;
  final DateTime publishedAt;
  final DateTime? visibleFrom;
  final DateTime? visibleUntil;
  final AnnouncementStatus status;

  /// De 1 a 5 si está en el carrusel; `null` si no.
  final int? position;

  /// El id de la primera imagen (`imagenPortada.id`), o `null` sin imágenes.
  final int? coverImageId;

  /// La miniatura de la portada (`imagenPortada.urlMiniatura`), o `null` si la
  /// novedad no tiene imágenes, la imagen no tiene miniatura o no se pudo
  /// firmar. La lista de gestión nunca recibe el original.
  final String? coverThumbnailUrl;

  String get displayTitle => title == null || title!.trim().isEmpty
      ? 'Novedad de la mutualista'
      : title!.trim();
}

/// Una posición del carrusel y la novedad que la ocupa.
class CarouselSlot {
  const CarouselSlot({required this.position, required this.announcementId});

  factory CarouselSlot.fromJson(Map<String, dynamic> json) => CarouselSlot(
    position: json['posicion'] as int,
    announcementId: json['anuncioId'] as int,
  );

  final int position;
  final int announcementId;

  Map<String, Object> toJson() => {
    'posicion': position,
    'anuncioId': announcementId,
  };
}
