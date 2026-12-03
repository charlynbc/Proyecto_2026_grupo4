import 'dart:async';

import 'package:agenda_medica/core/config/app_config.dart';
import 'package:agenda_medica/core/router/app_router.dart';
import 'package:agenda_medica/core/theme/app_theme.dart';
import 'package:agenda_medica/features/auth/models/user_role.dart';
import 'package:agenda_medica/features/auth/providers/session_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_image_provider.dart';
import 'package:agenda_medica/features/novedades/announcement_images.dart';
import 'package:agenda_medica/features/novedades/models/announcement.dart';
import 'package:agenda_medica/features/novedades/models/announcement_page.dart';
import 'package:agenda_medica/features/novedades/providers/announcements_provider.dart';
import 'package:agenda_medica/features/novedades/repositories/fake_announcements_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

class _Session extends SessionNotifier {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.authenticated,
    role: UserRole.socio,
    accessToken: 'test-session',
  );
}

/// Dos novedades con portada: la 2 con miniatura y la 1 sin ella.
class _News extends FakeAnnouncementsRepository {
  final items = [
    Announcement(
      id: 2,
      title: 'Con miniatura',
      publishedAt: DateTime.utc(2026, 11, 2),
      coverUrl: 'https://example.invalid/grande-2.png',
      coverImageId: 102,
      coverThumbnailUrl: 'https://example.invalid/mini-2.jpg',
    ),
    Announcement(
      id: 1,
      title: 'Sin miniatura',
      publishedAt: DateTime.utc(2026, 11, 1),
      coverUrl: 'https://example.invalid/grande-1.png',
      coverImageId: 101,
    ),
  ];

  @override
  Future<List<Announcement>> carousel() async => items;

  @override
  Future<AnnouncementPage> list({int page = 0}) async =>
      AnnouncementPage(items: items, page: page, total: items.length);
}

final List<String> _requested = [];

class _Source extends ImageProvider<_Source> {
  _Source(this.url);

  final String url;

  @override
  Future<_Source> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Source key, ImageDecoderCallback decode) {
    _requested.add(url);
    return OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
  }

  @override
  bool operator ==(Object other) => other is _Source && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

Future<void> _pump(WidgetTester tester, {double width = 1280}) async {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      useFakesProvider.overrideWithValue(true),
      sessionProvider.overrideWith(_Session.new),
      announcementsRepositoryProvider.overrideWith((ref) async => _News()),
    ],
  );
  addTearDown(() async {
    await unmountApp(tester);
    container.dispose();
  });
  final router = container.read(goRouterProvider)..go('/socio/cartelera');
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: appTheme, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _rowImage(int id) => find.descendant(
  of: find.byKey(Key('announcement-row-$id')),
  matching: find.byType(Image),
);

AnnouncementImageProvider _providerOf(WidgetTester tester, int id) =>
    tester.widget<Image>(_rowImage(id)).image as AnnouncementImageProvider;

void main() {
  setUp(() {
    _requested.clear();
    announcementSourceBuilder = _Source.new;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  tearDown(() => announcementSourceBuilder = announcementImageSource);

  for (final width in [1280.0, 400.0]) {
    testWidgets('con $width dp la fila usa la miniatura cuando existe', (
      tester,
    ) async {
      await _pump(tester, width: width);

      final provider = _providerOf(tester, 2);
      expect(provider.url, 'https://example.invalid/mini-2.jpg');
      expect(provider.variant, AnnouncementImageVariant.thumbnail);
      expect(provider.imageId, 102);
      expect(_rowImage(2), findsOneWidget);
    });

    testWidgets('con $width dp la fila usa el original si no hay miniatura', (
      tester,
    ) async {
      await _pump(tester, width: width);

      final provider = _providerOf(tester, 1);
      expect(provider.url, 'https://example.invalid/grande-1.png');
      expect(provider.variant, AnnouncementImageVariant.original);
      expect(_rowImage(1), findsOneWidget);
    });

    testWidgets('con $width dp nunca baja el original de una portada con '
        'miniatura', (tester) async {
      await _pump(tester, width: width);

      expect(
        _requested.contains('https://example.invalid/grande-2.png'),
        isFalse,
      );
      expect(_requested.toSet(), {
        'https://example.invalid/mini-2.jpg',
        'https://example.invalid/grande-1.png',
      });
    });
  }
}
