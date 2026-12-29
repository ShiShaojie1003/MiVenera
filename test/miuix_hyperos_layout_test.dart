import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/miuix_gradient_bar.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/foundation/sqlite_connection.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

/// Visible category rows on the HyperOS / Miuix settings home, grouped into
/// the three clusters defined by the page. Category 6 is debug-only and stays
/// out of the Miuix cluster list.
const _clusters = <(String, List<int>)>[
  ('Reading experience', [0, 1, 8]),
  ('Content & data', [2, 4, 9, 3]),
  ('More', [5, 10, 7]),
];

const _titles = <int, String>{
  0: 'Appearance & layout',
  1: 'Reading settings',
  2: 'Library & favorites',
  3: 'Sync & data',
  4: 'Browsing & filters',
  5: 'Network',
  7: 'About & help',
  8: 'AI Translation',
  9: 'Downloads & storage',
  10: 'Privacy & device',
};

const _descriptions = <int, String>{
  0: 'Theme, language and home layout',
  1: 'Page layout, gestures and reading display',
  2: 'Favorite folders and collection behavior',
  3: 'WebDAV, automatic backups and data transfer',
  4: 'Comic lists, sources and content filters',
  5: 'Proxy and DNS connections',
  7: 'Version, updates and help',
  8: 'Translation services, languages, models and performance',
  9: 'Downloads, folders and cache',
  10: 'App lock, background behavior and shortcuts',
};

/// The leading icons that the old settings list used before the HyperOS
/// redesign. None of them may be used as a category icon on the Miuix home.
const _oldLeadingIcons = <IconData>[
  Icons.palette_outlined,
  Icons.menu_book_outlined,
  Icons.favorite_border,
  Icons.cloud_outlined,
  Icons.explore_outlined,
  Icons.public,
  Icons.info_outline,
  Icons.translate,
  Icons.download_outlined,
  Icons.shield_outlined,
  Icons.bug_report_outlined,
];

bool _isHyperOsCard(Widget widget) {
  if (widget is! Material) return false;
  final shape = widget.shape;
  return shape is RoundedRectangleBorder &&
      shape.borderRadius == BorderRadius.circular(24);
}

Widget _miuixApp({required bool dark}) {
  return MaterialApp(
    theme: MiuixTheme.apply(
      ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
      ),
    ),
    home: const SettingsPage(),
  );
}

Future<void> _pumpMiuixSettings(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_miuixApp(dark: dark));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('miuix-hyperos-layout-');
    App.dataPath = temporary.path;
    App.cachePath = '${temporary.path}/cache';
    LocalManager().path = '${temporary.path}/comics';
    await AppTranslation.init();
    await appdata.init();
    appdata.settings[CacheManager.directorySetting] = '';
    CacheManager.instance = null;
    await CacheManager().ready;
  });

  tearDownAll(() async {
    await appdata.saveData(false);
    DatabaseGateway.instance.closeManaged('${App.dataPath}/cache.db');
    CacheManager.instance = null;
    await temporary.delete(recursive: true);
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['theme_mode'] = 'light';
    appdata.settings['color'] = 'blue';
    appdata.settings[kSystemStyleKey] = 'miuix';
    appdata.settings['deviceSpecificSettings'] = <String, dynamic>{};
    appdata.settings['comicSpecificSettings'] = <String, dynamic>{};
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = 'material';
  });

  testWidgets(
    'HyperOS settings groups every category into one continuous rounded card',
    (tester) async {
      // A tall viewport keeps all three clusters built at once so the card
      // structure can be inspected without scrolling rows out of the tree.
      await _pumpMiuixSettings(tester, size: const Size(390, 1400));
      expect(isMiuixStyle, isTrue);

      final settings = find.byType(SettingsPage);
      expect(settings, findsOneWidget);

      // The menu top uses the same fading gradient-blur band as the main
      // pages instead of a clipped opaque header.
      final gradient = find.byType(MiuixGradientTopBar);
      expect(gradient, findsOneWidget);
      expect(find.byType(MiuixGradientBarBackdrop), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The title sits centered in the flat Miuix masthead.
      expect(tester.getCenter(find.text('Settings')).dx, closeTo(390 / 2, 0.5));

      final theme = Theme.of(tester.element(settings));
      expect(theme.colorScheme.surface, const Color(0xFFF2F2F7));
      expect(theme.colorScheme.surfaceContainerLow, const Color(0xFFFFFFFF));

      final cards = find.descendant(
        of: settings,
        matching: find.byWidgetPredicate(_isHyperOsCard),
      );
      expect(cards, findsNWidgets(_clusters.length));

      // Category rows are InkWell rows (not ListTiles) and debug (6) is absent.
      expect(
        find.descendant(of: settings, matching: find.byType(ListTile)),
        findsNothing,
      );
      for (final id in _titles.keys) {
        final row = find.byKey(ValueKey('settings-category-$id'));
        expect(row, findsOneWidget, reason: 'category $id should exist');
        expect(
          tester.widget<InkWell>(row).onTap,
          isNotNull,
          reason: 'category $id should be tappable',
        );
      }
      expect(find.byKey(const ValueKey('settings-category-6')), findsNothing);

      // No old leading icons survive as category decoration.
      for (final icon in _oldLeadingIcons) {
        expect(
          find.descendant(of: settings, matching: find.byIcon(icon)),
          findsNothing,
          reason: 'leading icon $icon should not be used on the Miuix home',
        );
      }

      for (final (clusterTitle, ids) in _clusters) {
        expect(find.text(clusterTitle), findsOneWidget);

        final firstRow = find.byKey(ValueKey('settings-category-${ids.first}'));
        final card = find.ancestor(of: firstRow, matching: cards).first;
        final material = tester.widget<Material>(card);
        expect(material.color, const Color(0xFFFFFFFF));
        expect(material.clipBehavior, Clip.antiAlias);
        expect(material.shape, isA<RoundedRectangleBorder>());
        expect(
          (material.shape! as RoundedRectangleBorder).borderRadius,
          BorderRadius.circular(24),
        );

        // One card holds all and only the rows of its own cluster.
        final rowsInCard = find.descendant(
          of: card,
          matching: find.byWidgetPredicate((widget) {
            final key = widget.key;
            return key is ValueKey<String> &&
                key.value.startsWith('settings-category-');
          }),
        );
        expect(
          rowsInCard,
          findsNWidgets(ids.length),
          reason: '$clusterTitle should contain exactly its cluster rows',
        );

        // No dividers: the grouped rows form one continuous rounded surface.
        expect(
          find.descendant(of: card, matching: find.byType(Divider)),
          findsNothing,
          reason: '$clusterTitle should not use dividers',
        );
        expect(
          find.descendant(of: card, matching: find.byType(VerticalDivider)),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.byType(ListTile)),
          findsNothing,
        );

        final cardRect = tester.getRect(card);
        expect(cardRect.left, 16);
        expect(cardRect.right, 390 - 16);

        Rect? previous;
        for (final id in ids) {
          final row = find.byKey(ValueKey('settings-category-$id'));
          expect(
            find.descendant(of: card, matching: row),
            findsOneWidget,
            reason: 'category $id should be inside the $clusterTitle card',
          );

          // Labels and descriptions are both present inside the row.
          expect(
            find.descendant(of: row, matching: find.text(_titles[id]!)),
            findsOneWidget,
            reason: 'category $id title',
          );
          expect(
            find.descendant(of: row, matching: find.text(_descriptions[id]!)),
            findsOneWidget,
            reason: 'category $id description',
          );

          // The chevron is the only icon in a row: no leading icon.
          final rowIcons = tester
              .widgetList<Icon>(
                find.descendant(of: row, matching: find.byType(Icon)),
              )
              .toList();
          expect(
            rowIcons,
            hasLength(1),
            reason: 'category $id should have no leading icon',
          );
          expect(rowIcons.single.icon, Icons.chevron_right_rounded);

          // Rows fill the card width and touch vertically, so the card reads
          // as a single continuous surface rather than separate tiles.
          final rowRect = tester.getRect(row);
          expect(rowRect.left, closeTo(cardRect.left, 0.01));
          expect(rowRect.right, closeTo(cardRect.right, 0.01));
          expect(rowRect.height, greaterThanOrEqualTo(68));
          if (previous != null) {
            expect(
              rowRect.top,
              closeTo(previous.bottom, 0.01),
              reason: 'category $id should touch the row above it',
            );
          }
          previous = rowRect;
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HyperOS settings keeps the black canvas and dark grouped cards',
    (tester) async {
      await _pumpMiuixSettings(tester, size: const Size(390, 1400), dark: true);

      final settings = find.byType(SettingsPage);
      final theme = Theme.of(tester.element(settings));
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.surface, const Color(0xFF000000));
      expect(theme.colorScheme.surfaceContainerLow, const Color(0xFF1C1C1E));

      final cards = tester.widgetList<Material>(
        find.descendant(
          of: settings,
          matching: find.byWidgetPredicate(_isHyperOsCard),
        ),
      );
      expect(cards, hasLength(_clusters.length));
      expect(
        cards.map((material) => material.color),
        everyElement(const Color(0xFF1C1C1E)),
      );
      expect(
        find.descendant(
          of: settings,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material && widget.color == const Color(0xFF000000),
          ),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'every Miuix settings destination shares the reading-settings chrome',
    (tester) async {
      const destinations = <int, String>{
        0: 'Appearance & layout',
        2: 'Library & favorites',
        4: 'Browsing & filters',
        9: 'Downloads & storage',
        3: 'Sync & data',
        5: 'Network connection',
        10: 'Privacy & device',
        7: 'About & help',
      };
      for (final entry in destinations.entries) {
        await _pumpMiuixSettings(tester);
        final row = find.byKey(ValueKey('settings-category-${entry.key}'));
        final scrollable = find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(row, 120, scrollable: scrollable);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();

        expect(find.byType(Appbar), findsNothing);
        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        expect(find.text(entry.value), findsOneWidget);
        expect(
          find.byType(MiuixGradientBarBackdrop),
          findsOneWidget,
          reason: '${entry.value} should use the fading menu header',
        );
        expect(tester.takeException(), isNull, reason: entry.value);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);
      }
    },
  );

  testWidgets(
    'settings detail title rolls from left below back into the centred bar',
    (tester) async {
      await _pumpMiuixSettings(tester);
      final row = find.byKey(const ValueKey('settings-category-8'));
      final scrollable = find
          .descendant(of: find.byType(SettingsPage), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(row, 120, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      final title = find.text('AI Translation');
      expect(title, findsOneWidget);
      final expanded = tester.getRect(title);
      expect(expanded.left, lessThan(60));
      expect(expanded.center.dy, greaterThan(56));

      final pageScroll = find.byType(SmoothCustomScrollView).first;
      await tester.drag(pageScroll, const Offset(0, -140));
      await tester.pumpAndSettle();
      final collapsed = tester.getRect(title);
      expect(collapsed.center.dx, closeTo(195, 12));
      expect(collapsed.center.dy, closeTo(28, 8));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wide settings category switch animates with the Miuix side push',
    (tester) async {
      await _pumpMiuixSettings(tester, size: const Size(1100, 900));
      expect(find.text('Page animation'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('settings-category-5')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final proxy = find.text('Proxy');
      expect(proxy, findsOneWidget);
      final transition = find
          .ancestor(of: proxy, matching: find.byType(FractionalTranslation))
          .first;
      final dx = tester
          .widget<FractionalTranslation>(transition)
          .translation
          .dx;
      expect(dx, greaterThan(0));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FractionalTranslation>(
              find
                  .ancestor(
                    of: proxy,
                    matching: find.byType(FractionalTranslation),
                  )
                  .first,
            )
            .translation
            .dx,
        closeTo(0, 0.001),
      );
      expect(find.text('Proxy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Miuix category rows scroll, open their detail page and return back',
    (tester) async {
      await _pumpMiuixSettings(tester);

      final listView = find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(ListView),
      );
      expect(listView, findsOneWidget);
      final scrollable = find
          .descendant(of: listView, matching: find.byType(Scrollable))
          .first;

      // The last category lives below the fold on a phone-sized viewport.
      final aboutRow = find.byKey(const ValueKey('settings-category-7'));
      await tester.scrollUntilVisible(aboutRow, 120, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(aboutRow, findsOneWidget);
      expect(
        find.descendant(of: aboutRow, matching: find.text('About & help')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: aboutRow,
          matching: find.text('Version, updates and help'),
        ),
        findsOneWidget,
      );

      await tester.tap(aboutRow);
      await tester.pumpAndSettle();
      expect(find.byType(AboutSettings), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-category-7')), findsNothing);

      // Back returns to the grouped cards at the previous scroll position.
      await tester.tap(find.byTooltip('Back'.tl).last);
      await tester.pumpAndSettle();
      expect(find.byType(AboutSettings), findsNothing);
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(aboutRow, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
