import 'package:flutter/material.dart';

import '../announcement_cover_layers.dart';
import 'announcement_network_image.dart';

/// La portada de una novedad en una o dos capas.
///
/// Con una sola capa es una imagen común. Con dos, abajo va la miniatura (con
/// el [placeholder] y el [error] de siempre) y arriba el original: el
/// original no muestra ni placeholder ni error, así que si tarda o falla se
/// sigue viendo la miniatura, y cuando llega aparece encima con un fundido (sin
/// fundido si ya estaba en la caché o si el sistema pidió quitar animaciones).
class ProgressiveAnnouncementImage extends StatelessWidget {
  const ProgressiveAnnouncementImage({
    super.key,
    required this.imageId,
    required this.layers,
    required this.cacheWidth,
    required this.placeholder,
    required this.error,
    this.fit,
    this.semanticLabel,
  }) : assert(layers.length == 1 || layers.length == 2);

  final int? imageId;

  /// De abajo hacia arriba; una o dos.
  final List<CoverLayer> layers;
  final int? cacheWidth;
  final WidgetBuilder placeholder;
  final WidgetBuilder error;
  final BoxFit? fit;

  /// La etiqueta del único nodo semántico de la imagen. Sin ella, la imagen
  /// queda fuera de la semántica, como antes.
  final String? semanticLabel;

  /// El fundido dura lo suficiente para verse y no entorpecer.
  static const Duration fadeDuration = Duration(milliseconds: 250);

  @override
  Widget build(BuildContext context) {
    final bottom = AnnouncementNetworkImage(
      imageId: imageId,
      url: layers.first.url,
      variant: layers.first.variant,
      cacheWidth: cacheWidth,
      fit: fit,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      placeholder: placeholder,
      error: error,
    );
    if (layers.length == 1) return bottom;
    return Stack(
      fit: StackFit.expand,
      children: [
        bottom,
        AnnouncementNetworkImage(
          imageId: imageId,
          url: layers.last.url,
          variant: layers.last.variant,
          cacheWidth: cacheWidth,
          fit: fit,
          // Una sola vez para el lector de pantalla: la lee la capa de abajo.
          excludeFromSemantics: true,
          placeholder: (_) => const SizedBox.shrink(),
          error: (_) => const SizedBox.shrink(),
          frameBuilder: _fadeIn,
        ),
      ],
    );
  }

  static Widget _fadeIn(
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    // Ya estaba en la caché: aparece de inmediato.
    if (wasSynchronouslyLoaded) return child;
    if (frame == null) return const SizedBox.shrink();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return _FadeIn(child: child);
  }
}

class _FadeIn extends StatefulWidget {
  const _FadeIn({required this.child});

  final Widget child;

  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: ProgressiveAnnouncementImage.fadeDuration,
  )..forward();

  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    key: const Key('progressive-original-fade'),
    opacity: _opacity,
    child: widget.child,
  );
}
