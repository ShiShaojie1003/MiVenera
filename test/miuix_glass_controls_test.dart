import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Widget _app({
  required Widget home,
  bool dark = false,
  bool miuix = true,
  TextScaler? textScaler,
}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
  );
  return MaterialApp(
    theme: miuix ? MiuixTheme.apply(base) : base,
    builder: textScaler == null
        ? null
        : (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
    home: home,
  );
}

List<AppGlassMenuItem<String>> _items(int count) {
  return [
    for (var i = 0; i < count; i++)
      AppGlassMenuItem<String>(
        value: 'v$i',
        label: 'Option $i',
        icon: i == 0 ? Icons.sort : null,
      ),
  ];
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  testWidgets('AppGlassSurface renders blur, clip, highlight fill and rim', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        _app(
          dark: dark,
          home: const Scaffold(
            body: Center(
              child: AppGlassSurface(
                width: 200,
                height: 80,
                child: Center(child: Text('Glass')),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Glass'), findsOneWidget);
      final surface = find.byType(AppGlassSurface);
      expect(
        find.descendant(of: surface, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: surface, matching: find.byType(ClipRRect)),
        findsOneWidget,
      );

      final backdrop = tester.widget<BackdropFilter>(
        find.descendant(of: surface, matching: find.byType(BackdropFilter)),
      );
      expect(backdrop.filter, isA<ui.ImageFilter>());

      final decorations = tester
          .widgetList<DecoratedBox>(
            find.descendant(of: surface, matching: find.byType(DecoratedBox)),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .toList();
      final fill = decorations.firstWhere((d) => d.gradient != null);
      expect(fill.gradient, isA<LinearGradient>());
      expect((fill.gradient! as LinearGradient).colors, hasLength(2));
      final rim = decorations.firstWhere((d) => d.border != null);
      expect(rim.border, isA<Border>());
      expect((rim.border! as Border).top.width, 1);
      expect(tester.getSize(surface), const Size(200, 80));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('AppGlassSurface and controls work without MiuixTheme', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        miuix: false,
        home: const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppGlassSurface(
                  radius: 18,
                  padding: EdgeInsets.all(12),
                  child: Text('Plain Material'),
                ),
                SizedBox(height: 12),
                AppGlassCircleButton(icon: Icons.add, tooltip: 'Add'),
                SizedBox(height: 12),
                AppGlassChip(label: 'Tag', selected: true),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Plain Material'), findsOneWidget);
    expect(find.text('Tag'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppGlassCircleButton handles tap, long press and semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    var longPresses = 0;

    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Center(
            child: AppGlassCircleButton(
              icon: Icons.refresh,
              tooltip: 'Refresh',
              semanticLabel: 'Refresh library',
              onPressed: () => taps++,
              onLongPress: () => longPresses++,
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.refresh), findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    expect(find.bySemanticsLabel('Refresh library'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AppGlassCircleButton)),
      const Size(42, 42),
    );

    await tester.tap(find.byType(AppGlassCircleButton));
    // A tap plays the pressed-shrink before the callback fires.
    await tester.pump();
    await tester.pump(
      AppGlassMenuMetrics.pressShrinkDuration +
          const Duration(milliseconds: 10),
    );
    expect(taps, 1);
    expect(longPresses, 0);

    await tester.longPress(find.byType(AppGlassCircleButton));
    await tester.pump(const Duration(milliseconds: 50));
    expect(longPresses, 1);
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('disabled circle button ignores presses', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Center(
            child: AppGlassCircleButton(
              icon: Icons.delete,
              semanticLabel: 'Delete',
              enabled: false,
              onPressed: () => taps++,
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Delete')),
      isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
    );
    await tester.tap(find.byType(AppGlassCircleButton));
    await tester.pump();
    expect(taps, 0);
    semantics.dispose();
  });

  testWidgets(
    'selected circle button uses primaryContainer and onPrimaryContainer',
    (tester) async {
      await tester.pumpWidget(
        _app(
          home: const Scaffold(
            body: Center(
              child: AppGlassCircleButton(
                icon: Icons.favorite,
                selected: true,
                onPressed: null,
              ),
            ),
          ),
        ),
      );
      final context = tester.element(find.byType(AppGlassCircleButton));
      final scheme = Theme.of(context).colorScheme;
      final icon = tester.widget<Icon>(find.byIcon(Icons.favorite));
      expect(icon.color, scheme.onPrimaryContainer);
      final surface = tester.widget<AppGlassSurface>(
        find.byType(AppGlassSurface),
      );
      expect(surface.selected, isTrue);
      expect(surface.tint, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('AppGlassChip toggles selected state and fires onTap', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    var selected = true;

    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) => AppGlassChip(
                label: 'Completed',
                selected: selected,
                leadingIcon: Icons.check,
                onTap: () {
                  taps++;
                  setState(() => selected = !selected);
                },
              ),
            ),
          ),
        ),
      ),
    );

    final chip = find.byType(AppGlassChip);
    expect(find.bySemanticsLabel('Completed'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Completed')),
      isSemantics(
        isButton: true,
        isSelected: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    // Light theme selection uses the theme primary with contrasting onPrimary
    // content, so the selected capsule follows the accent color setting.
    final scheme = Theme.of(
      tester.element(find.byType(AppGlassChip)),
    ).colorScheme;
    var text = tester.widget<Text>(find.text('Completed'));
    expect(text.style?.color, scheme.onPrimary);
    var surface = tester.widget<AppGlassSurface>(find.byType(AppGlassSurface));
    expect(surface.tint, scheme.primary);
    expect(surface.tint?.a, 1.0);

    await tester.tap(chip);
    await tester.pump();

    expect(taps, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Completed')),
      isSemantics(isSelected: false, isEnabled: true, hasTapAction: true),
    );
    text = tester.widget<Text>(find.text('Completed'));
    expect(text.style?.color, isNot(Colors.white));
    surface = tester.widget<AppGlassSurface>(find.byType(AppGlassSurface));
    expect(surface.selected, isFalse);
    expect(surface.tint, isNull);
    semantics.dispose();
  });

  testWidgets(
    'dark theme selected chip uses the theme primary with onPrimary text',
    (tester) async {
      await tester.pumpWidget(
        _app(
          dark: true,
          home: const Scaffold(
            body: Center(
              child: AppGlassChip(label: 'Dark chip', selected: true),
            ),
          ),
        ),
      );
      final scheme = Theme.of(
        tester.element(find.byType(AppGlassChip)),
      ).colorScheme;
      final text = tester.widget<Text>(find.text('Dark chip'));
      expect(text.style?.color, scheme.onPrimary);
      final surface = tester.widget<AppGlassSurface>(
        find.byType(AppGlassSurface),
      );
      expect(surface.tint, scheme.primary);
      expect(surface.tint, isNot(const Color(0xFFE5E5E5)));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('showAppGlassMenu shows all labels and pops the tapped value', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    String? result;
    var completed = false;

    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  final value = await showAppGlassMenu<String>(
                    context: context,
                    items: [
                      ..._items(5),
                      const AppGlassMenuItem<String>(
                        value: 'disabled',
                        label: 'Disabled option',
                        enabled: false,
                      ),
                    ],
                    semanticLabel: 'Sort options',
                  );
                  result = value;
                  completed = true;
                },
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open menu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpAndSettle();

    for (var i = 0; i < 5; i++) {
      expect(find.text('Option $i'), findsOneWidget);
    }
    expect(find.text('Disabled option'), findsOneWidget);
    expect(find.bySemanticsLabel('Sort options'), findsOneWidget);
    expect(find.byIcon(Icons.sort), findsOneWidget);

    final surface = tester.widget<AppGlassSurface>(
      find.byType(AppGlassSurface),
    );
    expect(surface.blur, AppGlassMenuMetrics.blur);
    expect(surface.radius, AppGlassMenuMetrics.radius);
    expect(
      tester.getSize(find.byType(AppGlassSurface)).width,
      closeTo(AppGlassMenuMetrics.maxWidth, 0.01),
    );

    // A disabled row neither closes the menu nor completes the future.
    await tester.tap(find.text('Disabled option'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(completed, isFalse);
    expect(find.text('Option 0'), findsOneWidget);

    await tester.tap(find.text('Option 2'));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(result, 'v2');
    expect(find.byType(AppGlassSurface), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('tapping the barrier dismisses the menu with null', (
    tester,
  ) async {
    String? result = 'unset';
    var completed = false;

    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showAppGlassMenu<String>(
                    context: context,
                    items: _items(3),
                  );
                  completed = true;
                },
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open menu'));
    await tester.pumpAndSettle();
    expect(find.text('Option 0'), findsOneWidget);

    await tester.tapAt(const Offset(12, 300));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(result, isNull);
    expect(find.text('Option 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'showAppGlassMenu shows a check and selected semantics for marked rows',
    (tester) async {
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        _app(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showAppGlassMenu<String>(
                      context: context,
                      items: const [
                        AppGlassMenuItem<String>(
                          value: 'sort',
                          label: 'Sort',
                          icon: Icons.sort_rounded,
                          selected: true,
                        ),
                        AppGlassMenuItem<String>(
                          value: 'filter',
                          label: 'Filter',
                          icon: Icons.filter_alt_outlined,
                        ),
                      ],
                    );
                  },
                  child: const Text('Open menu'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open menu'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Sort')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Filter')),
        isSemantics(isButton: true, isSelected: false, hasTapAction: true),
      );

      // Tapping a selected entry still returns its value.
      await tester.tap(find.text('Sort'));
      await tester.pumpAndSettle();
      expect(find.text('Sort'), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets('menu returns immediately for an empty item list', (
    tester,
  ) async {
    Object? result = 'unset';
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showAppGlassMenu<String>(
                    context: context,
                    items: const [],
                  );
                },
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open menu'));
    await tester.pump();
    expect(result, isNull);
    expect(find.byType(AppGlassSurface), findsNothing);
  });

  testWidgets('menu scrolls on small screens with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    int? result;
    var completed = false;
    final items = [
      for (var i = 0; i < 12; i++)
        AppGlassMenuItem<int>(value: i, label: 'Menu entry number $i'),
    ];

    await tester.pumpWidget(
      _app(
        textScaler: const TextScaler.linear(1.3),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  final value = await showAppGlassMenu<int>(
                    context: context,
                    items: items,
                    semanticLabel: 'Long menu',
                  );
                  result = value;
                  completed = true;
                },
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open menu'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final panel = find.byType(AppGlassSurface);
    final panelRect = tester.getRect(panel);
    expect(
      panelRect.width,
      closeTo(320 * AppGlassMenuMetrics.widthFactor, 0.01),
    );
    expect(panelRect.width, lessThanOrEqualTo(320 * 0.75));
    expect(
      panelRect.height,
      lessThanOrEqualTo(568 * AppGlassMenuMetrics.heightFactor + 0.01),
    );
    expect(panelRect.left, greaterThanOrEqualTo(0));
    expect(panelRect.right, lessThanOrEqualTo(320));
    expect(panelRect.top, greaterThanOrEqualTo(0));
    expect(panelRect.bottom, lessThanOrEqualTo(568));
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(find.bySemanticsLabel('Long menu'), findsOneWidget);

    // The last item starts clipped below the panel and becomes reachable
    // after scrolling.
    expect(
      tester.getBottomLeft(find.text('Menu entry number 11')).dy,
      greaterThan(panelRect.bottom),
    );
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final lastItem = find.text('Menu entry number 11');
    expect(
      tester.getBottomLeft(lastItem).dy,
      lessThanOrEqualTo(panelRect.bottom + 0.01),
    );
    await tester.tap(lastItem);
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(result, 11);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu honours alignment, anchorOffset, width and maxHeight', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  showAppGlassMenu<String>(
                    context: context,
                    items: _items(3),
                    alignment: Alignment.bottomLeft,
                    anchorOffset: const Offset(20, -40),
                    width: 220,
                    maxHeight: 200,
                  );
                },
                child: const Text('Open menu'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open menu'));
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.byType(AppGlassSurface));
    expect(rect.width, 220);
    expect(
      rect.height,
      closeTo(
        3 * AppGlassMenuMetrics.rowMinHeight +
            2 * AppGlassMenuMetrics.panelVerticalPadding,
        0.01,
      ),
    );
    expect(rect.left, 20);
    expect(rect.bottom, closeTo(600 - 40, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact action menu keeps entry semantics and runs callback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var tapped = '';
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  showAppGlassActionMenu(
                    context: context,
                    title: 'Comic title',
                    subtitle: 'Author',
                    leading: const Icon(Icons.person),
                    entries: [
                      MenuEntry(
                        text: 'Read',
                        icon: Icons.menu_book,
                        role: MenuEntryRole.primary,
                        onClick: () => tapped = 'read',
                      ),
                      MenuEntry(
                        text: 'Favorite',
                        icon: Icons.favorite,
                        group: MenuGroup.organize,
                        onClick: () => tapped = 'fav',
                      ),
                      MenuEntry(
                        text: 'Share',
                        icon: Icons.share,
                        group: MenuGroup.more,
                        subtitle: 'Copy link',
                        onClick: () => tapped = 'share',
                      ),
                      MenuEntry(
                        text: 'Delete',
                        icon: Icons.delete,
                        destructive: true,
                        onClick: () => tapped = 'delete',
                      ),
                    ],
                  );
                },
                child: const Text('Open actions'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open actions'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final rect = tester.getRect(find.byType(AppGlassSurface));
    expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
    expect(rect.width, lessThanOrEqualTo(260));
    expect(
      rect.height,
      lessThanOrEqualTo(844 * AppGlassMenuMetrics.heightFactor + 0.01),
    );
    expect(find.text('Comic title'), findsOneWidget);
    expect(find.text('Author'), findsOneWidget);
    expect(find.text('Organize'), findsOneWidget);
    // The "More" group stays uncaptioned inside an overflow menu.
    expect(find.text('more'), findsNothing);
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Favorite'));
    await tester.pumpAndSettle();
    expect(tapped, 'fav');
    expect(find.byType(AppGlassSurface), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
