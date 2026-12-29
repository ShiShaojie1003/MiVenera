import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/read_later.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

const ValueKey<String> _morphKey = ValueKey('appGlassMenuMorph');
const double _panelWidth = AppGlassMenuMetrics.maxWidth;

const _comic = Comic(
  'Anchored comic',
  '',
  'anchor-test-id',
  'Author',
  ['genre:adventure'],
  'Description',
  'anchor-test-source',
  120,
  null,
);

Widget _app({required Widget home}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.light,
    ),
  );
  return MaterialApp(theme: MiuixTheme.apply(base), home: home);
}

Finder _moreButton() => find.descendant(
  of: find.byType(ComicTile),
  matching: find.widgetWithIcon(IconButton, Icons.more_horiz),
);

Rect _menuRect(WidgetTester tester) {
  final rect = appGlassMenuVisualRectForTesting(
    tester.element(find.byKey(_morphKey)),
  );
  expect(rect, isNotNull, reason: 'the menu morph should be mounted');
  return rect!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late String originalDataPath;

  setUpAll(() async {
    await AppTranslation.init();
    directory = Directory.systemTemp.createTempSync('venera-comic-menu-');
    originalDataPath = App.dataPath;
    App.dataPath = directory.path;
    await appdata.init();
    await HistoryManager().init();
    await LocalFavoritesManager().init();
    await ReadLaterManager().init();
  });

  tearDownAll(() async {
    await appdata.saveData(false);
    ReadLaterManager().close();
    LocalFavoritesManager().close();
    HistoryManager().close();
    App.dataPath = originalDataPath;
    directory.deleteSync(recursive: true);
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['blockedWords'] = <String>[];
    appdata.settings['comicDisplayMode'] = 'detailed';
    appdata.settings['comicTileScale'] = 1;
    appdata.settings['showPageCountOnTile'] = false;
    appdata.settings['showFavoriteStatusOnTile'] = false;
    appdata.settings['showReadLaterStatusOnTile'] = false;
    appdata.settings['showHistoryStatusOnTile'] = false;
    appdata.settings['systemStyle'] = 'miuix';
  });

  /// Runs [body] as an Android phone and always restores the platform
  /// override before the test finishes (the test binding asserts debug
  /// platform variables are unset at the end of each test body).
  Future<void> onAndroid(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pumpTile(
    WidgetTester tester, {
    required Alignment tileAlignment,
  }) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Align(
            alignment: tileAlignment,
            child: const SizedBox(
              width: 360,
              height: 180,
              child: ComicTile(comic: _comic),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('comic more button anchors the glass menu and opens below it', (
    tester,
  ) async {
    await onAndroid(() async {
      await pumpTile(tester, tileAlignment: Alignment.topCenter);
      final button = _moreButton();
      expect(button, findsOneWidget);
      final buttonRect = tester.getRect(button);
      expect(buttonRect.width, greaterThanOrEqualTo(48 - 0.01));
      expect(buttonRect.height, greaterThanOrEqualTo(48 - 0.01));
      expect(buttonRect.top, lessThan(300));

      await tester.tap(button);
      await tester.pump();
      expect(find.byKey(_morphKey), findsOneWidget);
      // The menu grows out of the button's own bounds, as a circle: the 48dp
      // square IconButton collapses with half its side as corner radius.
      final start = _menuRect(tester);
      expect(start, rectMoreOrLessEquals(buttonRect, epsilon: 0.05));
      final startRadius = appGlassMenuCornerRadiusForTesting(
        tester.element(find.byKey(_morphKey)),
      );
      expect(startRadius, closeTo(buttonRect.width / 2, 0.05));

      await tester.pumpAndSettle();
      final settled = _menuRect(tester);
      final gap = AppGlassMenuMetrics.adaptiveGap;
      // Upper half of the screen → opens below the button, right edge aligned
      // with the button's right edge, growing leftwards.
      expect(settled.top, closeTo(buttonRect.bottom + gap, 0.01));
      expect(settled.right, closeTo(buttonRect.right, 0.01));
      expect(settled.left, closeTo(buttonRect.right - _panelWidth, 0.01));
      expect(settled.left, greaterThanOrEqualTo(AppGlassMenuMetrics.inset));
      expect(
        settled.bottom,
        lessThanOrEqualTo(600 - AppGlassMenuMetrics.inset),
      );
      expect(settled.top, greaterThan(buttonRect.bottom));
      // Rows are laid out inside the panel and it settles at the glass radius.
      expect(find.text('Details'), findsOneWidget);
      final contentRect = tester.getRect(
        find.descendant(
          of: find.byKey(_morphKey),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(contentRect.left, greaterThanOrEqualTo(settled.left));
      expect(contentRect.right, lessThanOrEqualTo(settled.right));
      expect(contentRect.top, greaterThanOrEqualTo(settled.top));
      expect(contentRect.bottom, lessThanOrEqualTo(settled.bottom));

      await tester.tapAt(const Offset(10, 590));
      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('comic more button opens the glass menu above when near bottom', (
    tester,
  ) async {
    await onAndroid(() async {
      await pumpTile(tester, tileAlignment: Alignment.bottomCenter);
      final button = _moreButton();
      expect(button, findsOneWidget);
      final buttonRect = tester.getRect(button);
      expect(buttonRect.top, greaterThan(300));

      await tester.tap(button);
      await tester.pump();
      expect(find.byKey(_morphKey), findsOneWidget);
      final start = _menuRect(tester);
      expect(start, rectMoreOrLessEquals(buttonRect, epsilon: 0.05));

      await tester.pumpAndSettle();
      final settled = _menuRect(tester);
      final gap = AppGlassMenuMetrics.adaptiveGap;
      // Lower half of the screen → opens above the button, bottom edge just
      // above the button, right-aligned and growing leftwards.
      expect(settled.bottom, closeTo(buttonRect.top - gap, 0.01));
      expect(settled.right, closeTo(buttonRect.right, 0.01));
      expect(settled.left, closeTo(buttonRect.right - _panelWidth, 0.01));
      expect(settled.top, greaterThanOrEqualTo(AppGlassMenuMetrics.inset));
      expect(settled.bottom, lessThan(buttonRect.top));
      expect(find.text('Details'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('long-pressing the tile keeps the legacy location-based menu', (
    tester,
  ) async {
    await onAndroid(() async {
      await pumpTile(tester, tileAlignment: Alignment.topCenter);
      final tileRect = tester.getRect(find.byType(ComicTile));
      final expectedLocation =
          tileRect.topLeft +
          Offset((tileRect.width - 242) / 2, tileRect.height / 2);

      await tester.longPress(find.byType(ComicTile));
      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsOneWidget);
      final rect = _menuRect(tester);
      // The tile long-press path still opens the panel at the old location.
      expect(
        rect.left,
        closeTo(expectedLocation.dx - AppGlassMenuMetrics.inset, 0.01),
      );
      expect(
        rect.top,
        closeTo(expectedLocation.dy - AppGlassMenuMetrics.inset, 0.01),
      );
      expect(find.text('Details'), findsOneWidget);

      await tester.tapAt(const Offset(10, 590));
      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'non-Miuix style keeps the mobile bottom sheet for the comic more button',
    (tester) async {
      appdata.settings['systemStyle'] = 'material';
      await onAndroid(() async {
        await pumpTile(tester, tileAlignment: Alignment.topCenter);
        final button = _moreButton();
        expect(button, findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byKey(_morphKey), findsNothing);
        expect(find.byType(BottomSheet), findsOneWidget);
        await tester.tapAt(const Offset(400, 20));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.takeException(), isNull);
      });
    },
  );
}
