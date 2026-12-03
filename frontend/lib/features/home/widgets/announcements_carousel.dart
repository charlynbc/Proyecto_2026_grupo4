import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../novedades/announcement_cover_layers.dart';
import '../../novedades/announcement_images.dart';
import '../../novedades/models/announcement.dart';
import '../../novedades/widgets/progressive_announcement_image.dart';

/// El orden en que se precargan las portadas: la visible, la siguiente, la
/// anterior y las restantes de menor a mayor posición. El carrusel da la
/// vuelta: la siguiente de la última es la primera y la anterior de la primera
/// es la última.
List<int> carouselPrefetchOrder({required int visible, required int count}) {
  if (count <= 0) return const [];
  final first = {visible, (visible + 1) % count, (visible - 1 + count) % count};
  return [
    ...first,
    for (var index = 0; index < count; index++)
      if (!first.contains(index)) index,
  ];
}

/// El ancho, en dp, desde el cual el carrusel es "ancho": con menos se muestra
/// solo la miniatura de cada portada y con más, la miniatura y, encima, el
/// original apenas llega. También cambia el alto del carrusel.
const double kCarouselOriginalMinWidth = 720;

/// Si un carrusel de [width] dp de ancho es "ancho".
bool isWideCarousel(double width) => width >= kCarouselOriginalMinWidth;

/// Cuántas vueltas completas de páginas hay hacia cada lado de la inicial. El
/// carrusel es un `PageView` con muchas páginas que repiten las novedades con
/// módulo: así las flechas, los indicadores y el deslizado dan la vuelta con
/// el mismo mecanismo, sin saltos ni casos especiales en los extremos.
const int _kLaps = 1000;

/// Una portada por novedad. No consulta ni representa su detalle.
class AnnouncementsCarousel extends StatefulWidget {
  const AnnouncementsCarousel({
    super.key,
    required this.announcements,
    required this.onOpen,
    this.precache = precacheAnnouncementImage,
  });

  final List<Announcement> announcements;
  final ValueChanged<int> onOpen;

  /// Precarga las portadas; se inyecta en las pruebas.
  final AnnouncementImagePrecache precache;

  @override
  State<AnnouncementsCarousel> createState() => _AnnouncementsCarouselState();
}

class _AnnouncementsCarouselState extends State<AnnouncementsCarousel> {
  /// Con más de una novedad se empieza en el medio de las páginas repetidas,
  /// para poder ir hacia los dos lados; con una sola no hay nada que repetir.
  late final PageController _controller = PageController(
    initialPage: _startPage(widget.announcements.length),
  );

  /// La posición de la novedad visible (0 a cantidad - 1).
  int _index = 0;

  /// Si el carrusel es ancho (ver [isWideCarousel]), según el último ancho
  /// medido. De él dependen qué capas se dibujan y qué se precarga.
  bool? _wide;

  /// Lo que se dibuja de cada portada con el ancho actual.
  List<CoverLayer> _layersOf(Announcement announcement) =>
      coverLayersFor(announcement, wide: _wide ?? false);

  static int _startPage(int count) => count > 1 ? count * _kLaps : 0;

  static int _pageCount(int count) => count > 1 ? count * _kLaps * 2 : count;

  @override
  void initState() {
    super.initState();
    _prefetchAllAfterFrame();
  }

  @override
  void didUpdateWidget(AnnouncementsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(_coverKeys(oldWidget), _coverKeys(widget))) {
      _prefetchAllAfterFrame();
    }
    if (oldWidget.announcements.length != widget.announcements.length) {
      // Otra cantidad de novedades: se vuelve a la primera, en el medio.
      _index = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) {
          _controller.jumpToPage(_startPage(widget.announcements.length));
        }
      });
    }
  }

  /// Qué se muestra de cada portada: la URL y la variante de cada capa.
  List<String> _coverKeys(AnnouncementsCarousel carousel) => [
    for (final announcement in carousel.announcements)
      [
        for (final layer in _layersOf(announcement))
          '${layer.variant.name} ${layer.url}',
      ].join(' | '),
  ];

  /// La cadena de precarga que está vigente. Una lista nueva empieza otra y
  /// corta la anterior.
  int _chain = 0;

  /// Apenas llega la lista: precarga las portadas de a una, para que no
  /// compitan por ancho de banda con la portada visible, que es la que más
  /// importa.
  void _prefetchAllAfterFrame() {
    final chain = ++_chain;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || chain != _chain) return;
      _prefetchInOrder(chain);
    });
  }

  /// Precarga exactamente lo que se dibuja, de a una y esperando a que termine
  /// la anterior. Primero la capa de abajo de cada portada (la miniatura, o el
  /// original si no tiene miniatura): la de la portada visible, la siguiente,
  /// la anterior y las demás. Recién después, en el ancho amplio, los
  /// originales que van encima, en el mismo orden. Así el original nunca
  /// atrasa la miniatura de la portada visible. Un error de descarga no corta
  /// la cadena. Cambiar de página mientras corre no la reinicia.
  Future<void> _prefetchInOrder(int chain) async {
    final items = widget.announcements;
    final order = carouselPrefetchOrder(visible: _index, count: items.length);
    for (final layer in [0, 1]) {
      for (final index in order) {
        // Si se desmontó o llegó otra lista, no se pide nada más.
        if (!mounted || chain != _chain) return;
        final layers = _layersOf(items[index]);
        if (layers.length <= layer) continue;
        final announcement = items[index];
        // Se lee fuera del try: con el contexto desmontado tiene que fallar a
        // la vista, no tragarse el error. Eso lo evita el chequeo de `mounted`.
        final precache = widget.precache;
        final buildContext = context;
        final provider = announcementImageProvider(
          imageId: announcement.coverImageId,
          url: layers[layer].url,
          cacheWidth: kAnnouncementImageCacheWidth,
          variant: layers[layer].variant,
        );
        try {
          await precache(buildContext, provider);
        } catch (_) {
          // La pantalla ya muestra su propio placeholder si la imagen falla.
        }
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static const _duration = Duration(milliseconds: 250);

  /// Va a la novedad [index] sin dar la vuelta: se mueve la distancia que la
  /// separa de la visible, hacia adelante o hacia atrás.
  void _goTo(int index) {
    final current = _controller.page?.round() ?? _startPage(_count);
    _controller.animateToPage(
      current + (index - _index),
      duration: _duration,
      curve: Curves.easeOut,
    );
  }

  int get _count => widget.announcements.length;

  void _next() =>
      _controller.nextPage(duration: _duration, curve: Curves.easeOut);

  void _previous() =>
      _controller.previousPage(duration: _duration, curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final count = widget.announcements.length;
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = isWideCarousel(constraints.maxWidth);
        // Al cruzar el umbral cambia qué se dibuja: se precarga de nuevo.
        if (_wide != null && _wide != wide) _prefetchAllAfterFrame();
        _wide = wide;
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final height =
            (wide ? 280.0 : 320.0) +
            (textScale > 1 ? (textScale - 1) * 180 : 0);
        return Column(
          children: [
            SizedBox(
              height: height,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _pageCount(count),
                      onPageChanged: (page) =>
                          setState(() => _index = page % count),
                      itemBuilder: (context, page) {
                        final announcement = widget.announcements[page % count];
                        return _AnnouncementCard(
                          announcement: announcement,
                          layers: _layersOf(announcement),
                          onOpen: () => widget.onOpen(announcement.id),
                        );
                      },
                    ),
                  ),
                  if (count > 1) ...[
                    Positioned(
                      left: 12,
                      top: 56,
                      child: IconButton.filledTonal(
                        tooltip: 'Novedad anterior',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.95),
                          foregroundColor: colors.primary,
                        ),
                        onPressed: _previous,
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 56,
                      child: IconButton.filledTonal(
                        tooltip: 'Novedad siguiente',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.95),
                          foregroundColor: colors.primary,
                        ),
                        onPressed: _next,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (count > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < count; i++)
                    IconButton(
                      tooltip: 'Novedad ${i + 1} de $count',
                      isSelected: i == _index,
                      onPressed: () => _goTo(i),
                      iconSize: 12,
                      icon: Icon(
                        i == _index ? Icons.circle : Icons.circle_outlined,
                        color: i == _index
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.announcement,
    required this.layers,
    required this.onOpen,
  });

  final Announcement announcement;
  final List<CoverLayer> layers;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = announcement.summary?.trim();
    Widget placeholder() => ColoredBox(
      key: Key('announcement-placeholder-${announcement.id}'),
      color: theme.colorScheme.primaryContainer,
      child: Align(
        alignment: const Alignment(0, -0.55),
        child: Icon(
          Icons.campaign_outlined,
          size: 64,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );

    return Semantics(
      button: true,
      child: Material(
        child: InkWell(
          key: Key('announcement-${announcement.id}'),
          onTap: onOpen,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (layers.isEmpty)
                placeholder()
              else
                ProgressiveAnnouncementImage(
                  imageId: announcement.coverImageId,
                  layers: layers,
                  cacheWidth: kAnnouncementImageCacheWidth,
                  fit: BoxFit.cover,
                  placeholder: (_) => placeholder(),
                  error: (_) => placeholder(),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  color: Color.lerp(
                    theme.colorScheme.primary,
                    const Color(0xFF061C36),
                    0.75,
                  )!.withValues(alpha: 0.9),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        announcement.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (summary != null && summary.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 20,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            DateFormat('dd/MM/yyyy')
                                .format(announcement.publishedAt.toLocal()),
                            style: const TextStyle(color: Colors.white),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Ver novedad',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(
                                  Icons.arrow_forward,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
