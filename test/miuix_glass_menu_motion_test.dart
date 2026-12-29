import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

const ValueKey<String> _triggerKey = ValueKey('menuTrigger');
const ValueKey<String> _morphKey = ValueKey('appGlassMenuMorph');
final Size _buttonSize = const Size(42, 42);
const double _panelWidth = AppGlassMenuMetrics.maxWidth;

Widget _motionApp({required Widget home, bool disableAnimations = false}) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.light,
    ),
  );
  return MaterialApp(
    theme: MiuixTheme.apply(base),
    themeAnimationDuration: Duration.zero,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: disableAnimations),
      child: child!,
    ),
    home: home,
  );
}

double _buttonScale(WidgetTester tester) {
  final transition = tester.widget<ScaleTransition>(
    find.byKey(AppGlassCircleButton.pressScaleKey),
  );
  return transition.scale.value;
}

Rect _triggerRect(WidgetTester tester) {
  return tester.getRect(find.byKey(_triggerKey));
}

Rect _menuRect(WidgetTester tester) {
  final rect = appGlassMenuVisualRectForTesting(
    tester.element(find.byKey(_morphKey)),
  );
  expect(rect, isNotNull, reason: 'the menu morph should be mounted');
  return rect!;
}

double _rowOpacity(WidgetTester tester, String label) {
  final finder = find.ancestor(
    of: find.text(label),
    matching: find.byType(Opacity),
  );
  if (finder.evaluate().isEmpty) return 1.0;
  return tester.widget<Opacity>(finder.first).opacity;
}

Widget _pressButtonHarness({
  required VoidCallback onPressed,
  VoidCallback? onLongPress,
  bool disableAnimations = false,
}) {
  return _motionApp(
    disableAnimations: disableAnimations,
    home: Scaffold(
      body: Center(
        child: AppGlassCircleButton(
          key: _triggerKey,
          icon: Icons.more_horiz,
          tooltip: 'More',
          semanticLabel: 'Open menu',
          onPressed: onPressed,
          onLongPress: onLongPress,
        ),
      ),
    ),
  );
}

/// Pumps a top-right circular trigger that opens a glass menu anchored to
/// itself, and records the menu's returned value / selected action.
class _MenuHarness extends StatefulWidget {
  const _MenuHarness({
    super.key,
    this.useActionMenu = false,
    this.count = 5,
    this.noAnchor = false,
  });

  final bool useActionMenu;
  final int count;
  final bool noAnchor;

  @override
  State<_MenuHarness> createState() => _MenuHarnessState();
}

class _MenuHarnessState extends State<_MenuHarness> {
  bool _completed = false;
  String? _result;
  final List<int> launchedActions = <int>[];

  Future<void> _open(BuildContext triggerContext) async {
    final box = triggerContext.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    if (widget.useActionMenu) {
      await showAppGlassActionMenu(
        context: triggerContext,
        anchorRect: widget.noAnchor ? null : anchor,
        title: 'Actions',
        entries: [
          for (var i = 0; i < widget.count; i++)
            MenuEntry(
              text: 'Action $i',
              icon: Icons.edit,
              onClick: () => launchedActions.add(i),
            ),
        ],
      );
    } else {
      final value = await showAppGlassMenu<String>(
        context: triggerContext,
        anchorRect: widget.noAnchor ? null : anchor,
        items: [
          for (var i = 0; i < widget.count; i++)
            AppGlassMenuItem<String>(
              value: 'v$i',
              label: 'Option $i',
              icon: Icons.circle_outlined,
            ),
        ],
      );
      _result = value;
    }
    if (!mounted) return;
    setState(() => _completed = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 24, right: 16),
              child: Builder(
                builder: (triggerContext) => AppGlassCircleButton(
                  key: _triggerKey,
                  icon: Icons.more_horiz,
                  tooltip: 'More',
                  semanticLabel: 'Open menu',
                  onPressed: () => _open(triggerContext),
                ),
              ),
            ),
          ),
          if (_completed)
            Positioned(
              left: 16,
              bottom: 16,
              child: Text('result: ${_result ?? 'none'}'),
            ),
        ],
      ),
    );
  }
}

/// Samples the visual panel rectangle while opening/closing.
Future<List<Rect>> _sampleRects(
  WidgetTester tester,
  int frames,
  int stepMs,
) async {
  final rects = <Rect>[];
  for (var i = 0; i < frames; i++) {
    await tester.pump(Duration(milliseconds: stepMs));
    if (find.byKey(_morphKey).evaluate().isEmpty) break;
    rects.add(_menuRect(tester));
  }
  return rects;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
  });

  testWidgets('holding the circle shrinks immediately under the finger', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(_pressButtonHarness(onPressed: () => tapped++));
    expect(_triggerRect(tester).size, _buttonSize);

    final gesture = await tester.startGesture(_triggerRect(tester).center);
    await tester.pump();
    expect(_buttonScale(tester), closeTo(1.0, 1e-6));

    await tester.pump(const Duration(milliseconds: 30));
    final mid = _buttonScale(tester);
    expect(mid, lessThan(0.95), reason: 'shrink must start right on press');
    expect(mid, greaterThanOrEqualTo(AppGlassMenuMetrics.pressScale));
    // Scaling is paint-only: layout size stays untouched while pressed.
    expect(_triggerRect(tester).size, _buttonSize);

    // Hold well past the shrink: it settles fully pressed without firing.
    await tester.pump(const Duration(milliseconds: 250));
    expect(_buttonScale(tester), closeTo(AppGlassMenuMetrics.pressScale, 1e-6));
    expect(tapped, 0, reason: 'a held press fires on release, not on hold');

    await gesture.up();
    await tester.pump();
    expect(tapped, 1);
    await tester.pump(const Duration(milliseconds: 60));
    final restoring = _buttonScale(tester);
    expect(restoring, greaterThan(AppGlassMenuMetrics.pressScale));
    expect(restoring, lessThan(1.0));
    await tester.pumpAndSettle();
    expect(_buttonScale(tester), closeTo(1.0, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick tap plays the full shrink before invoking onPressed', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(_pressButtonHarness(onPressed: () => tapped++));

    await tester.tap(find.byKey(_triggerKey));
    await tester.pump();
    expect(tapped, 0, reason: 'the callback waits for the pressed shrink');

    await tester.pump(const Duration(milliseconds: 45));
    expect(_buttonScale(tester), lessThan(0.95));
    expect(tapped, 0);

    await tester.pump(const Duration(milliseconds: 60));
    expect(tapped, 1);
    await tester.pump(const Duration(milliseconds: 60));
    final restoring = _buttonScale(tester);
    expect(restoring, greaterThan(AppGlassMenuMetrics.pressScale));
    expect(restoring, lessThanOrEqualTo(1.0));
    await tester.pumpAndSettle();
    expect(_buttonScale(tester), closeTo(1.0, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('activation without a pointer press still shrinks and fires', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(_pressButtonHarness(onPressed: () => tapped++));

    // Keyboard/focus activation calls InkWell.onTap without a pointer-down.
    final inkWell = tester.widget<InkWell>(find.byType(InkWell));
    inkWell.onTap!();
    await tester.pump();
    expect(tapped, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tapped, 1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('tap cancel and long press restore the circle without a tap', (
    tester,
  ) async {
    var tapped = 0;
    var longPressed = 0;
    await tester.pumpWidget(
      _pressButtonHarness(
        onPressed: () => tapped++,
        onLongPress: () => longPressed++,
      ),
    );

    final gesture = await tester.startGesture(_triggerRect(tester).center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_buttonScale(tester), lessThan(0.95));
    await gesture.cancel();
    await tester.pump();
    expect(tapped, 0);
    await tester.pump(const Duration(milliseconds: 60));
    final canceling = _buttonScale(tester);
    expect(canceling, greaterThan(AppGlassMenuMetrics.pressScale));
    expect(canceling, lessThan(1.0));
    await tester.pumpAndSettle();
    expect(_buttonScale(tester), closeTo(1.0, 1e-6));
    expect(tapped, 0);
    expect(longPressed, 0);

    await tester.longPress(find.byKey(_triggerKey));
    expect(longPressed, 1);
    expect(tapped, 0);
    await tester.pumpAndSettle();
    expect(_buttonScale(tester), closeTo(1.0, 1e-6));
    expect(tapped, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled circle never shrinks or fires', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _motionApp(
        home: Scaffold(
          body: Center(
            child: AppGlassCircleButton(
              key: _triggerKey,
              icon: Icons.delete,
              semanticLabel: 'Delete',
              enabled: false,
              onPressed: () => tapped++,
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(_triggerRect(tester).center);
    await tester.pump(const Duration(milliseconds: 40));
    expect(_buttonScale(tester), 1.0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tapped, 0);
    expect(_buttonScale(tester), 1.0);
  });

  testWidgets(
    'reduced motion fires the circle tap immediately without shrink',
    (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _pressButtonHarness(disableAnimations: true, onPressed: () => tapped++),
      );

      final gesture = await tester.startGesture(_triggerRect(tester).center);
      await tester.pump();
      expect(_buttonScale(tester), 1.0);
      await gesture.up();
      expect(tapped, 1, reason: 'no delayed shrink under reduced motion');
      await tester.pump(const Duration(milliseconds: 30));
      expect(_buttonScale(tester), 1.0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pressed circle morphs into the opened list in one motion', (
    tester,
  ) async {
    await tester.pumpWidget(_motionApp(home: const _MenuHarness()));
    final anchor = _triggerRect(tester);
    expect(anchor.size, _buttonSize);

    await tester.tap(find.byKey(_triggerKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(_buttonScale(tester), lessThan(0.95));
    expect(
      find.byKey(_morphKey),
      findsNothing,
      reason: 'menu opens only after the button has shrunk',
    );

    await tester.pump(const Duration(milliseconds: 46));
    if (find.byKey(_morphKey).evaluate().isEmpty) {
      await tester.pump();
    }
    expect(find.byKey(_morphKey), findsOneWidget);
    // The button is still small at the exact moment the menu appears.
    expect(_buttonScale(tester), lessThan(0.95));

    // The panel starts as the trigger-sized rectangle, not a small popup.
    final start = _menuRect(tester);
    expect(start.left, closeTo(anchor.left, 0.01));
    expect(start.top, closeTo(anchor.top, 0.01));
    expect(start.width, closeTo(anchor.width, 0.01));
    expect(start.height, closeTo(anchor.height, 0.01));

    final widths = <double>[start.width];
    final opacities = <double>[_rowOpacity(tester, 'Option 4')];
    expect(opacities.first, lessThan(0.05));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byKey(_morphKey).evaluate().isEmpty) break;
      widths.add(_menuRect(tester).width);
      opacities.add(_rowOpacity(tester, 'Option 4'));
    }

    // Continuous growth across many frames, never a single-frame jump.
    for (var i = 1; i < widths.length; i++) {
      expect(
        widths[i],
        greaterThanOrEqualTo(widths[i - 1] - 1e-6),
        reason: 'panel width should grow monotonically at frame $i',
      );
    }
    final intermediate = widths
        .where((w) => w > widths.first + 1 && w < widths.last - 1)
        .length;
    expect(intermediate, greaterThanOrEqualTo(4), reason: 'widths=$widths');
    expect(widths.last, closeTo(_panelWidth, 0.05));

    // Rows fade/slide in after the morph starts, never before the button.
    for (var i = 1; i < opacities.length; i++) {
      expect(opacities[i], greaterThanOrEqualTo(opacities[i - 1] - 1e-6));
    }
    expect(opacities.last, closeTo(1.0, 1e-6));
    expect(
      opacities.any((o) => o > 0.05 && o < 0.95),
      isTrue,
      reason: 'last row should fade in gradually: $opacities',
    );

    await tester.pumpAndSettle();
    final settled = _menuRect(tester);
    expect(settled.width, closeTo(_panelWidth, 0.01));
    expect(
      settled.left,
      closeTo(anchor.left + anchor.width - _panelWidth, 0.01),
    );
    expect(settled.top, closeTo(anchor.top, 0.01));
    expect(
      settled.height,
      closeTo(5 * AppGlassMenuMetrics.rowMinHeight + 10, 0.01),
    );
    final surface = tester.getRect(
      find
          .descendant(
            of: find.byKey(_morphKey),
            matching: find.byType(AppGlassSurface),
          )
          .first,
    );
    expect(settled.left, closeTo(surface.left, 0.01));
    expect(settled.top, closeTo(surface.top, 0.01));
    expect(settled.width, closeTo(surface.width, 0.01));
    expect(settled.height, closeTo(surface.height, 0.01));
    for (var i = 0; i < 5; i++) {
      expect(find.text('Option $i'), findsOneWidget);
      expect(_rowOpacity(tester, 'Option $i'), 1.0);
    }
    // The button fully recovered behind the open panel.
    expect(_buttonScale(tester), closeTo(1.0, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing via an item collapses smoothly and returns its value', (
    tester,
  ) async {
    await tester.pumpWidget(_motionApp(home: const _MenuHarness()));
    await tester.tap(find.byKey(_triggerKey));
    await tester.pumpAndSettle();
    expect(_menuRect(tester).width, closeTo(_panelWidth, 0.01));

    await tester.tap(find.text('Option 2'));
    await tester.pump();
    final closing = <Rect>[];
    if (find.byKey(_morphKey).evaluate().isNotEmpty) {
      closing.add(_menuRect(tester));
    }
    closing.addAll(await _sampleRects(tester, 10, 20));
    expect(closing.length, greaterThanOrEqualTo(4));
    for (var i = 1; i < closing.length; i++) {
      expect(
        closing[i].width,
        lessThanOrEqualTo(closing[i - 1].width + 1e-6),
        reason: 'panel width should shrink monotonically at frame $i',
      );
    }
    expect(closing.last.width, lessThan(closing.first.width - 20));
    // The panel collapses back toward the trigger on screen.
    expect(closing.last.left, greaterThan(closing.first.left));
    expect(closing.last.right, lessThanOrEqualTo(closing.first.right + 1e-6));

    await tester.pumpAndSettle();
    expect(find.byKey(_morphKey), findsNothing);
    expect(find.text('result: v2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('barrier dismissal collapses smoothly and returns null', (
    tester,
  ) async {
    await tester.pumpWidget(_motionApp(home: const _MenuHarness()));
    await tester.tap(find.byKey(_triggerKey));
    await tester.pumpAndSettle();
    final full = _menuRect(tester).width;
    expect(full, closeTo(_panelWidth, 0.01));

    await tester.tapAt(const Offset(20, 300));
    await tester.pump();
    final w0 = _menuRect(tester).width;
    await tester.pump(const Duration(milliseconds: 40));
    final w1 = _menuRect(tester).width;
    expect(
      w1,
      lessThan(w0 - 20),
      reason: 'close should start shrinking at once',
    );
    expect(w1, greaterThan(_buttonSize.width));
    await tester.pumpAndSettle();
    expect(find.byKey(_morphKey), findsNothing);
    expect(find.text('result: none'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion opens the list instantly at full size', (
    tester,
  ) async {
    await tester.pumpWidget(
      _motionApp(disableAnimations: true, home: const _MenuHarness()),
    );
    await tester.tap(find.byKey(_triggerKey));
    expect(_buttonScale(tester), 1.0);
    await tester.pump();
    expect(find.byKey(_morphKey), findsOneWidget);
    expect(_menuRect(tester).width, closeTo(_panelWidth, 0.01));
    for (var i = 0; i < 5; i++) {
      expect(_rowOpacity(tester, 'Option $i'), 1.0);
    }
    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.byKey(_morphKey), findsNothing);
    expect(find.text('result: none'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu without an anchor still morphs from a rounded fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      _motionApp(home: const _MenuHarness(noAnchor: true)),
    );
    final trigger = _triggerRect(tester);
    await tester.tap(find.byKey(_triggerKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byKey(_morphKey).evaluate().isEmpty) {
      await tester.pump();
    }
    expect(find.byKey(_morphKey), findsOneWidget);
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
    expect(start.width, lessThan(trigger.width + _panelWidth));

    final rects = await _sampleRects(tester, 20, 20);
    final widths = <double>[start.width, ...rects.map((r) => r.width)];
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], greaterThanOrEqualTo(widths[i - 1] - 1e-6));
    }
    expect(
      widths.where((w) => w > widths.first + 1 && w < widths.last - 1).length,
      greaterThanOrEqualTo(4),
      reason: 'widths=$widths',
    );
    await tester.pumpAndSettle();
    final settled = _menuRect(tester);
    expect(settled.width, closeTo(_panelWidth, 0.01));
    expect(settled.right, lessThanOrEqualTo(800 + 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('action menu shares the trigger morph and selection path', (
    tester,
  ) async {
    final key = GlobalKey<_MenuHarnessState>();
    await tester.pumpWidget(
      _motionApp(home: _MenuHarness(key: key, useActionMenu: true, count: 4)),
    );
    final anchor = _triggerRect(tester);
    await tester.tap(find.byKey(_triggerKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(_buttonScale(tester), lessThan(0.95));
    await tester.pump(const Duration(milliseconds: 46));
    if (find.byKey(_morphKey).evaluate().isEmpty) {
      await tester.pump();
    }
    expect(find.byKey(_morphKey), findsOneWidget);
    final start = _menuRect(tester);
    expect(start.left, closeTo(anchor.left, 0.01));
    expect(start.top, closeTo(anchor.top, 0.01));
    expect(start.width, closeTo(anchor.width, 0.01));

    final rects = await _sampleRects(tester, 20, 20);
    final widths = <double>[start.width, ...rects.map((r) => r.width)];
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], greaterThanOrEqualTo(widths[i - 1] - 1e-6));
    }
    expect(
      widths.where((w) => w > widths.first + 1 && w < widths.last - 1).length,
      greaterThanOrEqualTo(4),
      reason: 'widths=$widths',
    );
    await tester.pumpAndSettle();
    final settled = _menuRect(tester);
    expect(settled.width, closeTo(_panelWidth, 0.01));
    expect(settled.right, closeTo(anchor.right, 0.01));
    expect(settled.top, closeTo(anchor.top, 0.01));
    for (var i = 0; i < 4; i++) {
      expect(find.text('Action $i'), findsOneWidget);
    }

    await tester.tap(find.text('Action 1'));
    await tester.pumpAndSettle();
    expect(find.byKey(_morphKey), findsNothing);
    expect(key.currentState!.launchedActions, [1]);
    expect(tester.takeException(), isNull);
  });
}
