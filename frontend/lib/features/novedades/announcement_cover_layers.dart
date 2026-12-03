import 'package:flutter/foundation.dart';

import 'announcement_image_provider.dart';
import 'models/announcement.dart';

/// Una imagen que se dibuja para una portada: de dónde se baja y de qué
/// variante es (la variante es parte de la clave de la caché).
@immutable
class CoverLayer {
  const CoverLayer(this.url, this.variant);

  final String url;
  final AnnouncementImageVariant variant;

  @override
  bool operator ==(Object other) =>
      other is CoverLayer && other.url == url && other.variant == variant;

  @override
  int get hashCode => Object.hash(url, variant);

  @override
  String toString() => 'CoverLayer(${variant.name}, $url)';
}

/// Las imágenes que se muestran para la portada de [announcement], de abajo
/// hacia arriba. Es la única fuente de la URL y la variante: la usan tanto la
/// tarjeta como la precarga, para que nunca se precargue algo distinto de lo
/// que se muestra.
///
/// - Con miniatura y [wide] falso: una capa, la miniatura.
/// - Con miniatura y [wide] verdadero: la miniatura abajo y el original arriba
///   (el original reemplaza a la miniatura cuando termina de bajar).
/// - Sin miniatura: una capa, el original, y su variante es `original`, la
///   misma entrada de la caché que usa el detalle.
/// - Sin portada: ninguna.
List<CoverLayer> coverLayersFor(
  Announcement announcement, {
  required bool wide,
}) {
  final original = announcement.coverUrl;
  if (original == null) return const [];
  final thumbnail = announcement.coverThumbnailUrl;
  final hasThumbnail =
      thumbnail != null && thumbnail.trim().isNotEmpty && thumbnail != original;
  if (!hasThumbnail) {
    return [CoverLayer(original, AnnouncementImageVariant.original)];
  }
  return [
    CoverLayer(thumbnail, AnnouncementImageVariant.thumbnail),
    if (wide) CoverLayer(original, AnnouncementImageVariant.original),
  ];
}
