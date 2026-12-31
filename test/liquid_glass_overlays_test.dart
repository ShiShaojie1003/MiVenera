import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/context.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/translations.dart';

Future<BuildContext> mountGlassPage(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  Widget? body,
}) async {
  late BuildContext page;
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => OverlayWidget(child!),
      home: Builder(
        builder: (context) {
          page = context;
          return Scaffold(body: body ?? const SizedBox.expand());
        },
      ),
    ),
  );
  return page;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppTranslation.init();
    appdata.settings['language'] = 'en-US';
  });

  setUp(() {
    appdata.settings[kSystemStyleKey] = AppSystemStyle.liquidGlass.value;
  });

  tearDown(() {
    appdata.settings[kSystemStyleKey] = AppSystemStyle.miuix.value;
  });

  group('Liquid Glass overlays', () {
    testWidgets('showToast mounts GlassToast and replacement dismisses it', (
      tester,
    ) async {
      final page = await mountGlassPage(tester);
      expect(isLiquidGlassStyle, isTrue);

      showToast(context: page, message: 'First glass toast');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('First glass toast'), findsOneWidget);
      expect(tester.takeException(), isNull);

      showToast(context: page, message: 'Second glass toast');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('First glass toast'), findsNothing);
      expect(find.text('Second glass toast'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Auto-dismiss after the 4s default duration.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Second glass toast'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showToast handles missing Overlay and renders action label', (
      tester,
    ) async {
      // Context without Overlay at all: showToast must be a safe no-op.
      late BuildContext bareContext;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              bareContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(Overlay.maybeOf(bareContext), isNull);
      showToast(context: bareContext, message: 'No overlay');
      await tester.pump();
      expect(find.text('No overlay'), findsNothing);

      final page = await mountGlassPage(tester);
      showToast(
        context: page,
        message: 'Undo toast',
        actionLabel: 'Undo',
        onAction: () {},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Undo'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('showToast action dismisses glass toast and fires callback', (
      tester,
    ) async {
      final page = await mountGlassPage(tester);
      var actionCount = 0;
      showToast(
        context: page,
        message: 'Deleted item',
        actionLabel: 'Undo',
        onAction: () => actionCount++,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Deleted item'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(actionCount, 1);
      expect(find.text('Deleted item'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('context.showMessage shows a Liquid Glass toast', (
      tester,
    ) async {
      final page = await mountGlassPage(tester);
      page.showMessage(message: 'Extension toast');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Extension toast'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'showConfirmDialog returns true on confirm and false on cancel',
      (tester) async {
        final page = await mountGlassPage(tester);
        var confirmed = 0;

        Future<bool?> open() => showConfirmDialog(
          context: page,
          title: 'Delete item?',
          content: 'This cannot be undone.',
          confirmText: 'Delete',
          destructive: true,
          onConfirm: () => confirmed++,
        );

        final future1 = open();
        await tester.pumpAndSettle();
        expect(find.byType(GlassDialog), findsOneWidget);
        expect(find.byType(ContentDialog), findsNothing);

        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(await future1, isTrue);
        expect(confirmed, 1);

        final future2 = open();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(await future2, isFalse);
        expect(confirmed, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('showInfoDialog and showInputDialog use GlassDialog', (
      tester,
    ) async {
      final page = await mountGlassPage(tester);
      showInfoDialog(context: page, title: 'Info', content: 'Glass info body');
      await tester.pumpAndSettle();
      expect(find.byType(GlassDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      String? submitted;
      showInputDialog(
        context: page,
        title: 'Rename',
        initialValue: 'Initial',
        inputValidator: RegExp(r'^[a-zA-Z0-9]+$'),
        onConfirm: (value) {
          submitted = value;
          if (value == 'bad value') return 'Invalid name';
          return null;
        },
      );
      await tester.pumpAndSettle();
      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'new name');
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(submitted, isNull);
      expect(find.text('Invalid input'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'newName');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(submitted, 'newName');
      expect(find.byType(GlassDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ContentDialog renders glass chrome and glass action row', (
      tester,
    ) async {
      var saved = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ContentDialog(
              title: 'Custom content',
              content: const Text('Arbitrary body content'),
              actions: [
                OutlinedButton(onPressed: () {}, child: const Text('Cancel')),
                FilledButton(
                  onPressed: () => saved++,
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Custom content'), findsOneWidget);
      expect(find.text('Arbitrary body content'), findsOneWidget);
      expect(find.widgetWithText(GlassButton, 'Cancel'), findsOneWidget);
      expect(find.widgetWithText(GlassButton, 'Save'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Save'));
      await tester.pump();
      expect(saved, 1);
      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.backgroundColor, Colors.transparent);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showLoadingDialog keeps working with glass ContentDialog', (
      tester,
    ) async {
      final page = await mountGlassPage(tester);
      final controller = showLoadingDialog(
        page,
        title: 'Exporting',
        message: 'Preparing',
        withProgress: true,
      );
      controller.setProgress(0.5);
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsOneWidget);
      expect(find.byType(GlassProgressIndicator), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      controller.close();
      await tester.pumpAndSettle();
      expect(controller.closed, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showMenuX opens glass menu, fires callback and closes', (
      tester,
    ) async {
      final page = await mountGlassPage(tester);
      var tapped = 0;
      var deleted = 0;

      final future = showMenuX(page, const Offset(100, 100), [
        MenuEntry(
          text: 'Read now',
          icon: Icons.book_outlined,
          onClick: () => tapped++,
        ),
        MenuEntry(text: 'Export', group: MenuGroup.export, onClick: () {}),
        MenuEntry(text: 'Delete', destructive: true, onClick: () => deleted++),
      ], title: 'Comic');

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byType(GlassListTile), findsWidgets);
      expect(find.text('Read now'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Read now'));
      await tester.pumpAndSettle();
      await future;

      expect(tapped, 1);
      expect(deleted, 0);
      expect(find.text('Read now'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Select opens glass option sheet and reports selected index', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: _SelectHarness(onSelected: (_) {})),
          ),
        ),
      );
      await tester.tap(find.byType(GlassButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('Option B'), findsWidgets);
      await tester.tap(find.text('Option C').last);
      await tester.pumpAndSettle();
      expect(find.text('Option C'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PopUpWidgetScaffold uses glass back button and matte card', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PopUpWidgetScaffold(
            title: 'Details',
            body: const Center(child: Text('Popup body')),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(GlassIconButton), findsOneWidget);
      expect(find.byType(GlassContainer), findsOneWidget);
      expect(find.text('Popup body'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _SelectHarness extends StatefulWidget {
  const _SelectHarness({required this.onSelected});

  final ValueChanged<int> onSelected;

  @override
  State<_SelectHarness> createState() => _SelectHarnessState();
}

class _SelectHarnessState extends State<_SelectHarness> {
  var current = 'Option A';

  @override
  Widget build(BuildContext context) {
    return Select(
      current: current,
      values: const ['Option A', 'Option B', 'Option C'],
      onTap: (index) {
        widget.onSelected(index);
        setState(() => current = ['Option A', 'Option B', 'Option C'][index]);
      },
    );
  }
}
