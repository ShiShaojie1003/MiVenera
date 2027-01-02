import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/pages/comic_details_page/comic_page.dart';
import 'package:venera/theme/miuix/miuix_comic_cover_flight.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  final bytes = Uint8List.fromList(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    ),
  );

  setUpAll(() async {
    Log.isMuted = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    temp = Directory.systemTemp.createTempSync('venera-detail-flight-');
    App.dataPath = temp.path;
    App.cachePath = '${temp.path}/cache';
    await appdata.init();
    await AppTranslation.init();
    await JsEngine().init();
    await ComicSourceManager().init();
    await LocalManager().init();
    await HistoryManager().init();
    await LocalFavoritesManager().init();
    App.isInitialized = true;
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'comic details is laid out on the first frame so the cover Hero starts',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final provider = MemoryImage(bytes);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: Scaffold(
            body: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  nav.currentState!.push(
                    MaterialPageRoute<void>(
                      builder: (_) => ComicPage(
                        id: 'c1',
                        sourceKey: 'probe',
                        heroID: 'probe-cover',
                        coverImage: provider,
                        cover: 'cover',
                        title: 'Probe',
                      ),
                    ),
                  );
                },
                child: MiuixComicCoverFlight(
                  tag: 'miuix.comic.cover:probe-cover',
                  image: provider,
                  child: const SizedBox(width: 80, height: 120),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(MiuixComicCoverFlight));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(
        find.byKey(const ValueKey('miuix-comic-cover-flight-shuttle')),
        findsOneWidget,
        reason:
            'the destination detail page must be laid out on the first frame '
            'so HeroController can measure the cover',
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(
        tester
            .getSize(find.byType(MiuixComicCoverFlight).last)
            .width,
        96,
        reason: 'the landed cover must match the detail layout width',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
