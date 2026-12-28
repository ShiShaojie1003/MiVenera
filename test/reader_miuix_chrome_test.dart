import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/window_frame.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/image_translation/translation_config.dart';
import 'package:venera/foundation/image_translation/translation_service.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/network/images.dart';
import 'package:venera/pages/reader/reader.dart';
import 'package:venera/pages/reader/reader_glass.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

class _CachedPage implements File {
  _CachedPage(this.bytes);

  final Uint8List bytes;
  var reads = 0;

  @override
  String get path => 'translation-shortcut-test.png';
  @override
  Future<Uint8List> readAsBytes() async {
    reads++;
    return bytes;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PageCache implements CacheManager {
  final pages = <String, File>{};

  @override
  Future<File?> findCache(String key, [int duration = 604800000]) async =>
      pages[key];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sourceKey = 'translation_shortcut_test';
  const comicId = 'shortcut-comic';
  const chapterId = 'chapter-two';
  const chapters = ComicChapters({'chapter-one': 'One', chapterId: 'Two'});
  final images = [
    for (var page = 1; page <= 4; page++)
      'https://translation-shortcut.invalid/$page.png',
  ];
  late Directory temporary;
  late ComicSource source;
  late _CachedPage translated;

  Future<_CachedPage> page(Color color) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(color, ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(300, 600);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return _CachedPage(bytes!.buffer.asUint8List());
  }

  setUpAll(() async {
    Log.isMuted = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    temporary = Directory.systemTemp.createTempSync('translation-shortcut-');
    App.dataPath = temporary.path;
    App.cachePath = '${temporary.path}/cache';
    await appdata.init();
    await AppTranslation.init();
    await JsEngine().init();
    await ComicSourceManager().init();
    await LocalManager().init();
    await HistoryManager().init();
    await LocalFavoritesManager().init();
    debugDefaultTargetPlatformOverride = null;
    source = ComicSource(
      'Translation shortcut test',
      sourceKey,
      null,
      null,
      null,
      null,
      const [],
      null,
      null,
      null,
      null,
      (id, chapter) async {
        return Res(List<String>.of(images));
      },
      (image, cid, eid) async {
        throw const HttpException('Network is disabled in this test');
      },
      null,
      '',
      '',
      '1.0.0',
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      false,
      false,
      null,
      null,
    );
    ComicSourceManager().add(source);
    final original = await page(Colors.green);
    translated = await page(Colors.purple);
    final cache = _PageCache();
    for (final chapter in chapters.ids) {
      for (var index = 0; index < images.length; index++) {
        cache.pages[ImageDownloader.imageCacheKey(
              images[index],
              sourceKey,
              comicId,
              chapter,
            )] =
            original;
        final key = ImageTranslationService.cacheKeyFor(
          sourceKey,
          comicId,
          chapter,
          index + 1,
        );
        cache.pages[ImageTranslationService.renderedKey(
              key,
              TranslationConfig.of(comicId, sourceKey).mode,
            )] =
            translated;
      }
    }
    CacheManager.instance = cache;
  });

  tearDownAll(() async {
    ImageDownloader.cancelAllLoadingImages();
    ComicSourceManager().remove(sourceKey);
    await appdata.saveData(false);
    LocalFavoritesManager().close();
    HistoryManager().close();
    LocalManager().close();
    JsEngine().dispose();
    CacheManager.instance = null;
    App.isBackgroundTask = false;
    Log.isMuted = false;
    debugDefaultTargetPlatformOverride = null;
    final parent = Directory.systemTemp.absolute.path;
    if (!temporary.absolute.path.startsWith(
      '$parent${Platform.pathSeparator}',
    )) {
      throw StateError('Test directory must remain inside system temp');
    }
    await temporary.delete(recursive: true);
  });

  testWidgets(
    'miuix reader chrome renders glass top and bottom bars and keeps actions reachable',
    (tester) async {
      App.isBackgroundTask = true;
      const windowChannel = MethodChannel('window_manager');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (call) async => false,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        ),
      );
      for (final entry in <String, dynamic>{
        'language': 'en-US',
        'adaptiveReading': false,
        'readerScreenPicNumberForPortrait': 1,
        'readerScreenPicNumberForLandscape': 1,
        'showSingleImageOnFirstPage': false,
        'showChapterComments': false,
        'enableContinuousChapterReading': false,
        'enableClockAndBatteryInfoInReader': false,
        'enableTurnPageByVolumeKey': false,
        'autoRemoveFromReadLater': false,
        'enablePageAnimation': false,
        'limitImageWidth': false,
        'autoFullscreenOnRead': false,
        'preloadImageCount': 0,
        'imageTranslationProviders': <dynamic>[],
        'keyboardShortcuts': <String, dynamic>{},
        'readerMode': 'galleryLeftToRight',
      }.entries) {
        appdata.settings[entry.key] = entry.value;
      }
      appdata.settings[kSystemStyleKey] = 'miuix';
      addTearDown(() => appdata.settings[kSystemStyleKey] = 'material');
      tester.view.physicalSize = const Size(800, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> pumpIo() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }

      final history = History.fromMap({
        'id': comicId,
        'type': source.intKey,
        'title': 'Shortcut test',
        'ep': 2,
        'page': 2,
      });
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: App.rootNavigatorKey,
          builder: (context, child) => WindowFrame(child!),
          home: Scaffold(
            body: Reader(
              type: ComicType(source.intKey),
              cid: comicId,
              name: 'Shortcut test',
              chapters: chapters,
              history: history,
              initialChapter: 2,
              initialPage: 2,
              author: '',
              tags: const [],
            ),
          ),
        ),
      );
      final dynamic reader = tester.state(find.byType(Reader));
      for (var i = 0; i < 100; i++) {
        await pumpIo();
        if (!reader.isLoading &&
            PaintingBinding.instance.imageCache.pendingImageCount == 0) {
          break;
        }
      }
      expect(reader.isLoading, isFalse);
      await tester.pumpAndSettle();

      final scaffoldFinder = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString().contains('_ReaderScaffold'),
      );
      expect(scaffoldFinder, findsOneWidget);
      final dynamic scaffold = tester.state(scaffoldFinder);
      scaffold.openOrClose();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Glass top fade and glass surfaces are in place.
      expect(find.byType(ReaderGlassTopFade), findsOneWidget);
      expect(find.byType(ReaderGlassSurface), findsWidgets);
      expect(find.byType(ReaderGlassCircleButton), findsWidgets);

      // Top bar: back, title pill, more.
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text('Shortcut test'), findsOneWidget);
      expect(find.text('Two'), findsWidgets);
      expect(find.byTooltip('more'), findsOneWidget);
      expect(find.text('E2 : P2'), findsOneWidget);

      // Bottom row keeps the five labeled entries plus More.
      for (final label in [
        'Night mode',
        'Favorite',
        'Auto',
        'Chapters',
        'Settings',
        'More',
      ]) {
        expect(find.text(label), findsOneWidget, reason: 'label $label');
      }
      expect(find.byTooltip('Previous page'), findsOneWidget);
      expect(find.byTooltip('Next page'), findsOneWidget);

      // Chapters drawer opens from the glass action row.
      await tester.tap(find.byTooltip('Chapters'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('One'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Night mode toggles through the glass button.
      final before = appdata.settings['readerNightMode'];
      final nightModeTooltip = find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            widget.message != null &&
            widget.message!.startsWith('Night mode'),
      );
      expect(nightModeTooltip, findsOneWidget);
      await tester.tap(nightModeTooltip);
      await tester.pumpAndSettle();
      expect(appdata.settings['readerNightMode'], isNot(before));
      await tester.tap(nightModeTooltip);
      await tester.pumpAndSettle();
      expect(appdata.settings['readerNightMode'], before);

      // Secondary actions stay reachable in the More menu.
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Save Image'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Top More menu still opens the reader menu entries.
      await tester.tap(find.byTooltip('more'));
      await tester.pumpAndSettle();
      expect(find.text('Share'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Narrow landscape viewport: chrome still lays out without overflow.
      tester.view.physicalSize = const Size(800, 360);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ReaderGlassSurface), findsWidgets);
      expect(find.text('E2 : P2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 2));
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    timeout: const Timeout(Duration(seconds: 120)),
  );
}
