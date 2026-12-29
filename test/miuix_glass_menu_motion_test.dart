import 'package:flutter/foundation.dart';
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

/// Corner radius the morph is painting at the current frame.
double _menuRadius(WidgetTester tester) {
  final radius = appGlassMenuCornerRadiusForTesting(
    tester.element(find.byKey(_morphKey)),
  );
  expect(radius, isNotNull, reason: 'the menu morph should be mounted');
  return radius!;
}

/// Radius of the glass surface that paints the morphing panel background.
double _shellRadius(WidgetTester tester) {
  final surface = tester.widget<AppGlassSurface>(
    find
        .descendant(
          of: find.byKey(_morphKey),
          matching: find.byType(AppGlassSurface),
        )
        .first,
  );
  return surface.radius;
}

/// Waits until the pressed circle has fired and the menu route is mounted.
Future<Rect> _waitForMorph(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 45));
  await tester.pump(const Duration(milliseconds: 46));
  if (find.byKey(_morphKey).evaluate().isEmpty) {
    await tester.pump();
  }
  expect(find.byKey(_morphKey), findsOneWidget);
  return _menuRect(tester);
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
    this.adaptivePlacement = false,
    this.triggerShape = AppGlassMenuTriggerShape.auto,
    this.triggerAlignment = Alignment.topRight,
    this.triggerPadding = const EdgeInsets.only(top: 24, right: 16),
    this.anchorRectOverride,
    this.instantDismiss = false,
  });

  final bool useActionMenu;
  final int count;
  final bool noAnchor;
  final bool adaptivePlacement;
  final AppGlassMenuTriggerShape triggerShape;
  final Alignment triggerAlignment;
  final EdgeInsets triggerPadding;
  final Rect? anchorRectOverride;
  final bool instantDismiss;

  @override
  State<_MenuHarness> createState() => _MenuHarnessState();
}

class _MenuHarnessState extends State<_MenuHarness> {
  bool _completed = false;
  String? _result;
  final List<int> launchedActions = <int>[];

  Future<void> _open(BuildContext triggerContext) async {
    final box = triggerContext.findRenderObject()! as RenderBox;
    final anchor =
        widget.anchorRectOverride ??
        (box.localToGlobal(Offset.zero) & box.size);
    if (widget.useActionMenu) {
      await showAppGlassActionMenu(
        context: triggerContext,
        anchorRect: widget.noAnchor ? null : anchor,
        adaptivePlacement: widget.adaptivePlacement,
        triggerShape: widget.triggerShape,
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
        adaptivePlacement: widget.adaptivePlacement,
        triggerShape: widget.triggerShape,
        items: [
          for (var i = 0; i < widget.count; i++)
            AppGlassMenuItem<String>(
              value: 'v$i',
              label: 'Option $i',
              icon: Icons.circle_outlined,
              instantDismiss: widget.instantDismiss,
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
            alignment: widget.triggerAlignment,
            child: Padding(
              padding: widget.triggerPadding,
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

  testWidgets(
    'instantDismiss removes the menu without the collapse-back morph',
    (tester) async {
      final key = GlobalKey<_MenuHarnessState>();
      await tester.pumpWidget(
        _motionApp(home: _MenuHarness(key: key, instantDismiss: true)),
      );
      await tester.tap(find.byKey(_triggerKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsOneWidget);

      await tester.tap(find.text('Option 1'));
      await tester.pump();
      expect(find.byKey(_morphKey), findsNothing);
      expect(key.currentState!._result, 'v1');
      expect(tester.takeException(), isNull);
    },
  );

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

  testWidgets(
    'circular trigger collapses into a true circle and eases to the panel radius',
    (tester) async {
      await tester.pumpWidget(_motionApp(home: const _MenuHarness()));
      final anchor = _triggerRect(tester);
      expect(anchor.size, _buttonSize);

      await tester.tap(find.byKey(_triggerKey));
      final start = await _waitForMorph(tester);

      // At the start the morph is exactly the 42dp button bounds and the
      // painted corner radius is half its side: a real circle. The old
      // implementation scaled the 24dp rounded rectangle down, which left a
      // nearly rectangular silhouette (effective radius ~4dp) instead.
      expect(start.left, closeTo(anchor.left, 0.01));
      expect(start.top, closeTo(anchor.top, 0.01));
      expect(start.width, closeTo(anchor.width, 0.01));
      expect(start.height, closeTo(anchor.height, 0.01));
      final startRadius = _menuRadius(tester);
      expect(startRadius, closeTo(anchor.width / 2, 0.05));
      expect(_shellRadius(tester), closeTo(anchor.width / 2, 0.05));
      expect(
        startRadius,
        greaterThan(AppGlassMenuMetrics.triggerRoundedRadius),
      );

      final radii = <double>[startRadius];
      final surfaceRadii = <double>[_shellRadius(tester)];
      final widths = <double>[start.width];
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (find.byKey(_morphKey).evaluate().isEmpty) break;
        radii.add(_menuRadius(tester));
        surfaceRadii.add(_shellRadius(tester));
        widths.add(_menuRect(tester).width);
      }
      for (var i = 1; i < radii.length; i++) {
        expect(
          radii[i],
          greaterThanOrEqualTo(radii[i - 1] - 1e-6),
          reason: 'corner radius should grow monotonically: $radii',
        );
        expect(
          radii[i],
          lessThanOrEqualTo(AppGlassMenuMetrics.radius + 1e-6),
          reason: 'radius must never overshoot the settled value: $radii',
        );
        expect(
          radii[i],
          closeTo(surfaceRadii[i], 1e-6),
          reason: 'the painted shell and the clip around the rows must agree',
        );
      }
      final intermediate = radii
          .where(
            (r) =>
                r > startRadius + 0.2 && r < AppGlassMenuMetrics.radius - 0.2,
          )
          .length;
      expect(
        intermediate,
        greaterThanOrEqualTo(4),
        reason: 'the radius should animate smoothly: $radii',
      );
      expect(radii.last, closeTo(AppGlassMenuMetrics.radius, 1e-6));
      expect(widths.last, closeTo(_panelWidth, 0.05));

      await tester.pumpAndSettle();
      expect(_menuRadius(tester), closeTo(AppGlassMenuMetrics.radius, 1e-6));
      expect(_shellRadius(tester), closeTo(AppGlassMenuMetrics.radius, 1e-6));
      expect(_menuRect(tester).width, closeTo(_panelWidth, 0.01));
      for (var i = 0; i < 5; i++) {
        expect(_rowOpacity(tester, 'Option $i'), 1.0);
      }

      // Closing mirrors the motion: the radius shrinks back to the circle.
      await tester.tap(find.text('Option 1'));
      await tester.pump();
      final closingRadii = <double>[];
      if (find.byKey(_morphKey).evaluate().isNotEmpty) {
        closingRadii.add(_menuRadius(tester));
      }
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (find.byKey(_morphKey).evaluate().isEmpty) break;
        closingRadii.add(_menuRadius(tester));
      }
      expect(closingRadii.length, greaterThanOrEqualTo(4));
      for (var i = 1; i < closingRadii.length; i++) {
        expect(
          closingRadii[i],
          lessThanOrEqualTo(closingRadii[i - 1] + 1e-6),
          reason: 'corner radius should shrink monotonically: $closingRadii',
        );
        expect(closingRadii[i], greaterThanOrEqualTo(anchor.width / 2 - 1e-6));
      }
      expect(
        closingRadii.last,
        lessThan(22),
        reason: 'the panel should be nearly circular again: $closingRadii',
      );

      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsNothing);
      expect(find.text('result: v1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rectangular triggers keep a rounded-rect silhouette unless the shape is overridden',
    (tester) async {
      Future<void> check({
        required Rect anchorRect,
        required AppGlassMenuTriggerShape shape,
        required double expectedStartRadius,
      }) async {
        await tester.pumpWidget(
          _motionApp(
            home: _MenuHarness(
              triggerShape: shape,
              anchorRectOverride: anchorRect,
            ),
          ),
        );
        await tester.tap(find.byKey(_triggerKey));
        final start = await _waitForMorph(tester);
        expect(start.width, closeTo(anchorRect.width, 0.01));
        expect(start.height, closeTo(anchorRect.height, 0.01));
        expect(
          _menuRadius(tester),
          closeTo(expectedStartRadius, 0.05),
          reason: 'shape=$shape anchor=$anchorRect',
        );
        expect(
          _shellRadius(tester),
          closeTo(expectedStartRadius, 0.05),
          reason: 'shape=$shape anchor=$anchorRect',
        );
        await tester.pumpAndSettle();
        expect(
          _menuRadius(tester),
          closeTo(AppGlassMenuMetrics.radius, 1e-6),
          reason: 'the panel always settles at the glass radius',
        );
        expect(_shellRadius(tester), closeTo(AppGlassMenuMetrics.radius, 1e-6));
        await tester.tapAt(const Offset(20, 300));
        await tester.pumpAndSettle();
        expect(find.byKey(_morphKey), findsNothing);
      }

      // Non-square trigger in auto mode: rounded rectangle, radius clamped to
      // the trigger's shorter side.
      const wideAnchor = Rect.fromLTWH(620, 120, 60, 30);
      await check(
        anchorRect: wideAnchor,
        shape: AppGlassMenuTriggerShape.auto,
        expectedStartRadius: AppGlassMenuMetrics.triggerRoundedRadius,
      );
      // Explicit circle on a non-square trigger: radius = half the short side.
      await check(
        anchorRect: wideAnchor,
        shape: AppGlassMenuTriggerShape.circle,
        expectedStartRadius: 15,
      );
      // Explicit rounded rectangle on the 42dp square button.
      await check(
        anchorRect: _triggerRect(tester),
        shape: AppGlassMenuTriggerShape.roundedRect,
        expectedStartRadius: AppGlassMenuMetrics.triggerRoundedRadius,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('adaptive menu opens downwards from an upper trigger', (
    tester,
  ) async {
    const top = 150.0;
    await tester.pumpWidget(
      _motionApp(
        home: const _MenuHarness(
          adaptivePlacement: true,
          count: 5,
          triggerPadding: EdgeInsets.only(top: top, right: 16),
        ),
      ),
    );
    final anchor = _triggerRect(tester);
    expect(anchor.top, closeTo(top, 0.01));
    expect(anchor.top, lessThan(300));

    await tester.tap(find.byKey(_triggerKey));
    final start = await _waitForMorph(tester);
    expect(start, rectMoreOrLessEquals(anchor, epsilon: 0.01));

    final frames = <Rect>[start];
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byKey(_morphKey).evaluate().isEmpty) break;
      frames.add(_menuRect(tester));
    }
    final settled = frames.last;
    final gap = AppGlassMenuMetrics.adaptiveGap;
    // Opens below the button, a small gap away, right-aligned to its right
    // edge and growing leftwards.
    expect(settled.top, closeTo(anchor.bottom + gap, 0.01));
    expect(settled.right, closeTo(anchor.right, 0.01));
    expect(settled.left, closeTo(anchor.right - _panelWidth, 0.01));
    expect(settled.bottom, lessThanOrEqualTo(600 - AppGlassMenuMetrics.inset));
    // The morph travels from the button down-left toward the settled panel.
    for (var i = 1; i < frames.length; i++) {
      expect(frames[i].top, greaterThanOrEqualTo(frames[i - 1].top - 1e-6));
      expect(frames[i].left, lessThanOrEqualTo(frames[i - 1].left + 1e-6));
      expect(
        frames[i].bottom,
        greaterThanOrEqualTo(frames[i - 1].bottom - 1e-6),
      );
      expect(frames[i].right, closeTo(anchor.right, 0.01));
    }
    expect(
      frames.any(
        (r) =>
            r.left < anchor.left - 1 &&
            r.top > anchor.top + 1 &&
            r.top < settled.top - 1,
      ),
      isTrue,
      reason: 'expected an intermediate downward-left frame: $frames',
    );
    expect(find.text('Option 4'), findsOneWidget);
    expect(_rowOpacity(tester, 'Option 4'), 1.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adaptive menu opens upwards from a bottom trigger', (
    tester,
  ) async {
    await tester.pumpWidget(
      _motionApp(
        home: const _MenuHarness(
          adaptivePlacement: true,
          count: 5,
          triggerAlignment: Alignment.bottomRight,
          triggerPadding: EdgeInsets.only(bottom: 24, right: 16),
        ),
      ),
    );
    final anchor = _triggerRect(tester);
    expect(anchor.bottom, closeTo(600 - 24, 0.01));
    expect(anchor.top, greaterThan(300));

    await tester.tap(find.byKey(_triggerKey));
    final start = await _waitForMorph(tester);
    expect(start, rectMoreOrLessEquals(anchor, epsilon: 0.01));

    final frames = <Rect>[start];
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byKey(_morphKey).evaluate().isEmpty) break;
      frames.add(_menuRect(tester));
    }
    final settled = frames.last;
    final gap = AppGlassMenuMetrics.adaptiveGap;
    // Opens above the button: bottom hugs the button's top with the gap, the
    // right edge stays aligned and the panel grows leftwards.
    expect(settled.bottom, closeTo(anchor.top - gap, 0.01));
    expect(settled.right, closeTo(anchor.right, 0.01));
    expect(settled.left, closeTo(anchor.right - _panelWidth, 0.01));
    expect(settled.top, greaterThanOrEqualTo(AppGlassMenuMetrics.inset));
    expect(settled.bottom, lessThan(anchor.top));
    // The morph travels from the button up-left toward the settled panel.
    for (var i = 1; i < frames.length; i++) {
      expect(frames[i].top, lessThanOrEqualTo(frames[i - 1].top + 1e-6));
      expect(frames[i].bottom, lessThanOrEqualTo(frames[i - 1].bottom + 1e-6));
      expect(frames[i].left, lessThanOrEqualTo(frames[i - 1].left + 1e-6));
      expect(frames[i].right, closeTo(anchor.right, 0.01));
    }
    expect(
      frames.any(
        (r) =>
            r.top < anchor.top - 1 &&
            r.bottom > settled.bottom + 1 &&
            r.left < anchor.left - 1,
      ),
      isTrue,
      reason: 'expected an intermediate upward-left frame: $frames',
    );
    expect(find.text('Option 4'), findsOneWidget);
    expect(_rowOpacity(tester, 'Option 4'), 1.0);

    // The panel is interactive where it is shown.
    await tester.tap(find.text('Option 0'));
    await tester.pumpAndSettle();
    expect(find.byKey(_morphKey), findsNothing);
    expect(find.text('result: v0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adaptive panel is capped to the free space and scrolls', (
    tester,
  ) async {
    await tester.pumpWidget(
      _motionApp(
        home: const _MenuHarness(
          adaptivePlacement: true,
          count: 10,
          triggerPadding: EdgeInsets.only(top: 300, right: 16),
        ),
      ),
    );
    final anchor = _triggerRect(tester);
    expect(anchor.top, closeTo(300, 0.01));
    await tester.tap(find.byKey(_triggerKey));
    await _waitForMorph(tester);
    await tester.pumpAndSettle();
    final settled = _menuRect(tester);
    final gap = AppGlassMenuMetrics.adaptiveGap;
    final above = anchor.top - AppGlassMenuMetrics.inset - gap;
    final below = 600 - AppGlassMenuMetrics.inset - anchor.bottom - gap;
    final preferred = 600 * AppGlassMenuMetrics.heightFactor;
    expect(
      above,
      greaterThan(below),
      reason: 'this scenario opens upwards from just below the middle',
    );
    expect(
      above,
      lessThan(preferred),
      reason: 'the free space must be the limiting factor here',
    );
    expect(settled.height, closeTo(above, 0.01));
    expect(settled.top, closeTo(AppGlassMenuMetrics.inset, 0.01));
    expect(settled.bottom, closeTo(anchor.top - gap, 0.01));
    expect(settled.height, lessThan(preferred));

    // The list is taller than the capped panel, so the last row starts out of
    // view and becomes reachable by scrolling inside the panel.
    final scrollable = find.descendant(
      of: find.byKey(_morphKey),
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    final lastRow = find.text('Option 9');
    expect(lastRow, findsOneWidget);
    expect(tester.getRect(lastRow).bottom, greaterThan(settled.bottom));
    await tester.drag(scrollable, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(lastRow).bottom,
      lessThanOrEqualTo(settled.bottom + 0.01),
    );
    await tester.tap(lastRow);
    await tester.pumpAndSettle();
    expect(find.byKey(_morphKey), findsNothing);
    expect(find.text('result: v9'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'adaptive panel is clamped inside the safe area at the screen edge',
    (tester) async {
      await tester.pumpWidget(
        _motionApp(
          home: const _MenuHarness(
            adaptivePlacement: true,
            count: 4,
            triggerAlignment: Alignment.bottomRight,
            triggerPadding: EdgeInsets.zero,
          ),
        ),
      );
      final anchor = _triggerRect(tester);
      expect(anchor.right, closeTo(800, 0.01));
      expect(anchor.bottom, closeTo(600, 0.01));

      await tester.tap(find.byKey(_triggerKey));
      await _waitForMorph(tester);
      await tester.pumpAndSettle();
      final settled = _menuRect(tester);
      const inset = AppGlassMenuMetrics.inset;
      final panelHeight =
          4 * AppGlassMenuMetrics.rowMinHeight +
          AppGlassMenuMetrics.panelVerticalPadding * 2;
      expect(settled.height, closeTo(panelHeight, 0.01));
      expect(settled.width, closeTo(_panelWidth, 0.01));
      // The button is flush with the right edge: the panel's right edge
      // clamps to the safe inset while still growing leftwards.
      expect(settled.right, closeTo(800 - inset, 0.01));
      expect(settled.left, greaterThanOrEqualTo(inset));
      // Opens upwards, a gap above the flush-bottom button, inside the safe
      // area.
      expect(
        settled.bottom,
        closeTo(anchor.top - AppGlassMenuMetrics.adaptiveGap, 0.01),
      );
      expect(settled.top, greaterThanOrEqualTo(inset));
      expect(settled.bottom, lessThanOrEqualTo(600 - inset));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'legacy showMenuX without an anchor keeps its aligned placement and morph',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await tester.pumpWidget(
        _motionApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showMenuX(context, const Offset(160, 140), [
                    MenuEntry(
                      text: 'Legacy A',
                      icon: Icons.edit,
                      onClick: () {},
                    ),
                    MenuEntry(
                      text: 'Legacy B',
                      icon: Icons.delete,
                      onClick: () {},
                    ),
                  ]),
                  child: const Text('open legacy'),
                ),
              ),
            ),
          ),
        ),
      );
      expect(isMiuixStyle, isTrue);
      await tester.tap(find.text('open legacy'));
      await tester.pumpAndSettle();
      final rect = _menuRect(tester);
      // No anchor: the panel stays at location - inset (legacy alignment), not
      // relocated to a trigger.
      expect(rect.left, closeTo(160 - AppGlassMenuMetrics.inset, 0.01));
      expect(rect.top, closeTo(140 - AppGlassMenuMetrics.inset, 0.01));
      expect(rect.width, closeTo(_panelWidth, 0.01));
      expect(_menuRadius(tester), closeTo(AppGlassMenuMetrics.radius, 1e-6));
      expect(find.text('Legacy A'), findsOneWidget);
      expect(find.text('Legacy B'), findsOneWidget);
      await tester.tapAt(const Offset(700, 500));
      await tester.pumpAndSettle();
      expect(find.byKey(_morphKey), findsNothing);
      debugDefaultTargetPlatformOverride = null;
      expect(tester.takeException(), isNull);
    },
  );
}
