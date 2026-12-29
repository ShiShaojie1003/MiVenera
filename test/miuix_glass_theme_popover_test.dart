import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

const _morphKey = ValueKey('appGlassMenuMorph');
const _finalWidth = AppGlassMenuMetrics.maxWidth;

Widget _app({
  required Widget home,
  Color seed = Colors.blue,
  bool dark = false,
}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: seed,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
  );
  return MaterialApp(
    // Avoid AnimatedTheme lerping the previous case's colours into this one,
    // so each pumped scheme is observed immediately.
    theme: MiuixTheme.apply(base),
    themeAnimationDuration: Duration.zero,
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

List<MenuEntry> _actions(int count) {
  return [
    for (var i = 0; i < count; i++)
      MenuEntry(text: 'Action $i', icon: Icons.edit, onClick: () {}),
  ];
}

double _contrastRatio(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}

/// A header-like circular trigger at the top-right of the page. The callback
/// receives the trigger's own [BuildContext] and its global [Rect].
class _AnchorHarness extends StatelessWidget {
  const _AnchorHarness({
    required this.onOpen,
    this.padding = const EdgeInsets.only(top: 40, right: 16),
  });

  final void Function(BuildContext buttonContext, Rect anchorRect) onOpen;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: padding,
          child: Builder(
            builder: (buttonContext) {
              return SizedBox(
                key: const ValueKey('more-button'),
                width: 42,
                height: 42,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final box = buttonContext.findRenderObject()! as RenderBox;
                    final anchor = box.localToGlobal(Offset.zero) & box.size;
                    onOpen(buttonContext, anchor);
                  },
                  child: const Icon(Icons.more_horiz),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Pumps [_AnchorHarness], taps the trigger and advances one frame so the
/// dialog route is in the tree at the start of its transition.
Future<Rect> _openFromHeaderButton(
  WidgetTester tester,
  void Function(BuildContext buttonContext, Rect anchorRect) onOpen, {
  Color seed = Colors.blue,
  bool dark = false,
  EdgeInsets padding = const EdgeInsets.only(top: 40, right: 16),
}) async {
  Rect? anchor;
  await tester.pumpWidget(
    _app(
      seed: seed,
      dark: dark,
      home: _AnchorHarness(
        padding: padding,
        onOpen: (buttonContext, anchorRect) {
          anchor = anchorRect;
          onOpen(buttonContext, anchorRect);
        },
      ),
    ),
  );
  await tester.tap(find.byIcon(Icons.more_horiz));
  await tester.pump();
  return anchor!;
}

/// Current visual bounds of the menu panel while it morphs out of its trigger.
Rect _menuRect(WidgetTester tester) {
  final rect = appGlassMenuVisualRectForTesting(
    tester.element(find.byKey(_morphKey)),
  );
  expect(rect, isNotNull, reason: 'the morphing menu panel should be mounted');
  return rect!;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  testWidgets(
    'selected capsule tokens follow the theme primary in both modes',
    (tester) async {
      final captured =
          <String, ({AppGlassColors colors, ColorScheme scheme})>{};
      for (final dark in [false, true]) {
        for (final seed in [Colors.green, Colors.red, Colors.purple]) {
          await tester.pumpWidget(
            _app(
              dark: dark,
              seed: seed,
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    captured['$dark-$seed'] = (
                      colors: AppGlassColors.of(context),
                      scheme: Theme.of(context).colorScheme,
                    );
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          );
        }
      }

      for (final dark in [false, true]) {
        for (final seed in [Colors.green, Colors.red, Colors.purple]) {
          final entry = captured['$dark-$seed']!;
          final colors = entry.colors;
          final scheme = entry.scheme;
          final reason = 'dark=$dark seed=$seed';
          expect(colors.chipSelectedBackground, scheme.primary, reason: reason);
          expect(
            colors.chipSelectedForeground,
            scheme.onPrimary,
            reason: reason,
          );
          expect(
            colors.chipSelectedBorder,
            isNot(equals(Colors.white)),
            reason: reason,
          );
          expect(
            colors.chipSelectedBorder,
            Color.alphaBlend(
              Colors.white.withValues(alpha: dark ? 0.30 : 0.22),
              scheme.primary,
            ),
            reason: reason,
          );
          expect(colors.accent, scheme.primary, reason: reason);
          expect(
            _contrastRatio(
              colors.chipSelectedBackground,
              colors.chipSelectedForeground,
            ),
            greaterThanOrEqualTo(4.5),
            reason: 'selected capsule must stay readable ($reason)',
          );
        }
      }

      // Different accent choices must actually produce different capsule and
      // selected-glass colours instead of a fixed neutral pill.
      for (final mode in ['false', 'true']) {
        expect(
          captured['$mode-${Colors.green}']!.colors.chipSelectedBackground,
          isNot(captured['$mode-${Colors.red}']!.colors.chipSelectedBackground),
        );
        expect(
          captured['$mode-${Colors.green}']!.colors.selectedGradient,
          isNot(captured['$mode-${Colors.red}']!.colors.selectedGradient),
        );
        expect(
          captured['$mode-${Colors.green}']!.colors.selectedGradient,
          isNot(
            equals(captured['$mode-${Colors.green}']!.colors.controlGradient),
          ),
        );
      }
    },
  );

  testWidgets('selected AppGlassChip paints the theme primary and onPrimary', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        _app(
          dark: dark,
          seed: Colors.teal,
          home: const Scaffold(
            body: Center(
              child: AppGlassChip(label: 'Selected', selected: true),
            ),
          ),
        ),
      );
      final scheme = Theme.of(
        tester.element(find.byType(AppGlassChip)),
      ).colorScheme;
      final text = tester.widget<Text>(find.text('Selected'));
      final surface = tester.widget<AppGlassSurface>(
        find.byType(AppGlassSurface),
      );
      expect(surface.selected, isTrue);
      expect(surface.tint, scheme.primary);
      expect(text.style?.color, scheme.onPrimary);
      expect(
        _contrastRatio(surface.tint!, text.style!.color!),
        greaterThanOrEqualTo(4.5),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'anchored action menu is flush with the trigger and expands from it',
    (tester) async {
      late Rect triggerRect;
      await _openFromHeaderButton(tester, (context, anchorRect) {
        triggerRect = anchorRect;
        showAppGlassActionMenu(
          context: context,
          anchorRect: anchorRect,
          // Legacy offset must be ignored once an anchor is supplied.
          anchorOffset: const Offset(0, 44),
          entries: _actions(3),
        );
      });
      expect(triggerRect, const Rect.fromLTWH(742, 40, 42, 42));

      // The panel starts exactly at the trigger button and grows as one
      // continuous shape instead of fading in at a fixed small scale.
      final start = _menuRect(tester);
      expect(start.left, closeTo(triggerRect.left, 0.01));
      expect(start.top, closeTo(triggerRect.top, 0.01));
      expect(start.width, closeTo(triggerRect.width, 0.01));
      expect(start.height, closeTo(triggerRect.height, 0.01));

      await tester.pump(const Duration(milliseconds: 110));
      final mid = _menuRect(tester);
      expect(mid.width, greaterThan(start.width + 20));
      expect(mid.width, lessThan(_finalWidth));
      expect(mid.top, closeTo(triggerRect.top, 0.01));
      expect(mid.right, closeTo(triggerRect.right, 0.01));

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Final panel geometry is unchanged apart from the anchored placement:
      // same 240dp width, and its top-right corner sits on the trigger's.
      final rect = tester.getRect(find.byType(AppGlassSurface));
      expect(_menuRect(tester), rect);
      expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
      expect(rect.top, closeTo(triggerRect.top, 0.01));
      expect(rect.right, closeTo(triggerRect.right, 0.01));
      final surface = tester.widget<AppGlassSurface>(
        find.byType(AppGlassSurface),
      );
      expect(surface.radius, AppGlassMenuMetrics.radius);
      expect(surface.blur, AppGlassMenuMetrics.blur);
      expect(find.text('Action 0'), findsOneWidget);
      expect(find.text('Action 2'), findsOneWidget);
    },
  );

  testWidgets(
    'anchored generic menu honours custom alignment and keeps its size',
    (tester) async {
      const anchorRect = Rect.fromLTWH(379, 279, 42, 42);
      await _openFromHeaderButton(tester, (context, _) {
        showAppGlassMenu<String>(
          context: context,
          anchorRect: anchorRect,
          alignment: Alignment.center,
          items: _items(4),
        );
      });

      final start = _menuRect(tester);
      expect(start.left, closeTo(anchorRect.left, 0.01));
      expect(start.top, closeTo(anchorRect.top, 0.01));
      expect(start.width, closeTo(anchorRect.width, 0.01));
      expect(start.height, closeTo(anchorRect.height, 0.01));

      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byType(AppGlassSurface));
      expect(rect.center.dx, closeTo(anchorRect.center.dx, 0.01));
      expect(rect.center.dy, closeTo(anchorRect.center.dy, 0.01));
      expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
      expect(
        rect.height,
        closeTo(
          4 * AppGlassMenuMetrics.rowMinHeight +
              2 * AppGlassMenuMetrics.panelVerticalPadding,
          0.01,
        ),
      );
      final settled = _menuRect(tester);
      expect(settled.left, closeTo(rect.left, 0.01));
      expect(settled.top, closeTo(rect.top, 0.01));
      expect(settled.width, closeTo(rect.width, 0.01));
      expect(settled.height, closeTo(rect.height, 0.01));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('anchorContext reads the trigger RenderBox bounds', (
    tester,
  ) async {
    late Rect triggerRect;
    await _openFromHeaderButton(tester, (buttonContext, anchorRect) {
      triggerRect = anchorRect;
      showAppGlassActionMenu(
        context: buttonContext,
        anchorContext: buttonContext,
        entries: _actions(2),
      );
    });

    final start = _menuRect(tester);
    expect(start.left, closeTo(triggerRect.left, 0.01));
    expect(start.top, closeTo(triggerRect.top, 0.01));
    expect(start.width, closeTo(triggerRect.width, 0.01));
    expect(start.height, closeTo(triggerRect.height, 0.01));

    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(AppGlassSurface));
    expect(rect.top, closeTo(triggerRect.top, 0.01));
    expect(rect.right, closeTo(triggerRect.right, 0.01));
    expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('anchored menu near the bottom-right corner stays on screen', (
    tester,
  ) async {
    await _openFromHeaderButton(tester, (context, _) {
      showAppGlassActionMenu(
        context: context,
        anchorRect: const Rect.fromLTWH(790, 552, 42, 42),
        entries: _actions(6),
      );
    });
    // A mid-opening frame is sampled before settling.
    await tester.pump(const Duration(milliseconds: 110));
    final mid = _menuRect(tester);
    expect(mid.left, greaterThanOrEqualTo(0));
    expect(mid.top, greaterThanOrEqualTo(0));
    expect(mid.right, lessThanOrEqualTo(800 + 0.01));
    expect(mid.bottom, lessThanOrEqualTo(600 + 0.01));
    expect(mid.width, lessThan(_finalWidth));
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.byType(AppGlassSurface));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(800 + 0.01));
    expect(rect.bottom, lessThanOrEqualTo(600 + 0.01));
    // The off-screen portion is clamped inward without shrinking the panel.
    expect(rect.right, closeTo(800, 0.01));
    expect(rect.bottom, closeTo(600, 0.01));
    expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('anchored placement stays flush below a top safe-area inset', (
    tester,
  ) async {
    // 32dp status-bar inset with a header button sitting 7dp below it.
    tester.view.devicePixelRatio = 3.0;
    tester.view.padding = const FakeViewPadding(top: 32 * 3);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Rect triggerRect;
    await _openFromHeaderButton(tester, (context, anchorRect) {
      triggerRect = anchorRect;
      showAppGlassActionMenu(
        context: context,
        anchorRect: anchorRect,
        entries: _actions(3),
      );
    }, padding: const EdgeInsets.only(top: 32 + 7, right: 16));
    expect(triggerRect, const Rect.fromLTWH(742, 39, 42, 42));

    final start = _menuRect(tester);
    expect(start.left, closeTo(triggerRect.left, 0.01));
    expect(start.top, closeTo(triggerRect.top, 0.01));
    expect(start.width, closeTo(triggerRect.width, 0.01));
    expect(start.height, closeTo(triggerRect.height, 0.01));

    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(AppGlassSurface));
    // Panel top is exactly the trigger's top, not 32dp lower.
    expect(rect.top, closeTo(triggerRect.top, 0.01));
    expect(rect.right, closeTo(triggerRect.right, 0.01));
    expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy menus without an anchor morph from a fallback circle', (
    tester,
  ) async {
    await _openFromHeaderButton(tester, (context, _) {
      showAppGlassMenu<String>(
        context: context,
        items: _items(3),
        anchorOffset: const Offset(0, 44),
      );
    });

    final start = _menuRect(tester);
    expect(start.width, closeTo(AppGlassMenuMetrics.fallbackTriggerSize, 0.01));
    expect(
      start.height,
      closeTo(AppGlassMenuMetrics.fallbackTriggerSize, 0.01),
    );
    expect(start.left, greaterThanOrEqualTo(0));
    expect(start.top, greaterThanOrEqualTo(0));
    expect(start.right, lessThanOrEqualTo(800 + 0.01));
    expect(start.bottom, lessThanOrEqualTo(600 + 0.01));

    await tester.pump(const Duration(milliseconds: 110));
    final mid = _menuRect(tester);
    expect(mid.width, greaterThan(start.width + 20));
    expect(mid.width, lessThan(_finalWidth));

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Legacy alignment + anchorOffset placement is unchanged.
    final rect = tester.getRect(find.byType(AppGlassSurface));
    expect(_menuRect(tester), rect);
    expect(rect.top, closeTo(44, 0.01));
    expect(rect.right, closeTo(800 - AppGlassMenuMetrics.inset, 0.01));
    expect(rect.width, closeTo(AppGlassMenuMetrics.maxWidth, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'anchored menu reverses toward the trigger and survives rapid toggling',
    (tester) async {
      var openCount = 0;
      late Rect triggerRect;
      final anchor = await _openFromHeaderButton(tester, (context, anchorRect) {
        openCount++;
        triggerRect = anchorRect;
        showAppGlassActionMenu(
          context: context,
          anchorRect: anchorRect,
          entries: _actions(3),
        );
      });

      // Interrupt the opening animation with a barrier tap, then reopen.
      await tester.pump(const Duration(milliseconds: 120));
      final opening = _menuRect(tester);
      expect(opening.width, greaterThan(triggerRect.width + 20));
      expect(opening.width, lessThan(_finalWidth));
      await tester.tapAt(const Offset(20, 300));
      await tester.pump();
      // The reverse controller only has to travel back from the partial opening
      // value, so sample it early while the panel is visibly shrinking.
      await tester.pump(const Duration(milliseconds: 8));

      expect(find.byType(AppGlassSurface), findsOneWidget);
      final reversing = _menuRect(tester);
      expect(
        reversing.width,
        inExclusiveRange(triggerRect.width, opening.width),
      );
      expect(
        reversing.left,
        greaterThan(opening.left),
        reason: 'closing should collapse back toward the trigger on the right',
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppGlassSurface), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pumpAndSettle();
      expect(openCount, 2);
      expect(find.byType(AppGlassSurface), findsOneWidget);
      final rect = tester.getRect(find.byType(AppGlassSurface));
      expect(rect.top, closeTo(anchor.top, 0.01));
      expect(rect.right, closeTo(anchor.right, 0.01));
      expect(_menuRect(tester), rect);

      // Close and reopen once more, ensuring no route is left stuck.
      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();
      expect(find.byType(AppGlassSurface), findsNothing);

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(openCount, 3);
      expect(find.byType(AppGlassSurface), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
