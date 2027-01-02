import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/android_motion_config.dart';
import 'package:venera/foundation/android_native_bridge.dart';
import 'package:venera/theme/miuix/miuix_comic_cover_flight.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sharedViewChannel = MethodChannel('venera/android_shared_view');
  const capabilitiesChannel = MethodChannel('venera/android_capabilities');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final bytes = Uint8List.fromList(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    ),
  );

  late List<MethodCall> calls;

  setUp(() async {
    calls = <MethodCall>[];
    AndroidMotionConfig.resetForTests();
    AndroidMotionConfig.backend = AndroidMotionBackend.nativeFallback;
    messenger.setMockMethodCallHandler(capabilitiesChannel, (call) async {
      if (call.method == 'get') {
        return <String, Object?>{
          'sdkInt': 35,
          'refreshRate': 120.0,
          'supportsNativeSharedViewFallback': true,
          'supportsPredictiveBack': true,
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(sharedViewChannel, (call) async {
      calls.add(call);
      if (call.method == 'open') return true;
      if (call.method == 'isAvailable') return true;
      return true;
    });
    await AndroidNativeBridge.refreshCapabilities();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(capabilitiesChannel, null);
    messenger.setMockMethodCallHandler(sharedViewChannel, null);
    AndroidNativeBridge.debugSetCapabilitySnapshot(
      AndroidCapabilitySnapshot.empty,
    );
    AndroidMotionConfig.resetForTests();
  });

  Widget buildApp(ImageProvider provider) {
    Widget cover({required double width, required double height}) {
      return SizedBox(
        width: width,
        height: height,
        child: MiuixComicCoverFlight(
          tag: 'cover-test',
          image: provider,
          borderRadius: 8,
          child: Image(image: provider, fit: BoxFit.cover),
        ),
      );
    }

    return MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  PageRouteBuilder<void>(
                    transitionDuration: const Duration(milliseconds: 320),
                    reverseTransitionDuration: const Duration(
                      milliseconds: 260,
                    ),
                    pageBuilder: (_, _, _) => Scaffold(
                      body: Center(child: cover(width: 200, height: 300)),
                    ),
                  ),
                );
              },
              child: cover(width: 100, height: 150),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'cover flight hands over to the Android shared view when ready',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      final provider = MemoryImage(bytes);
      final dpr =
          PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;

      await tester.pumpWidget(buildApp(provider));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('miuix-comic-cover-flight-shuttle')),
        findsNothing,
      );

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      await tester.pump(const Duration(milliseconds: 32));

      final open = calls.where((c) => c.method == 'open').toList();
      expect(open, hasLength(1));
      final arguments = Map<String, Object?>.from(open.single.arguments as Map);
      expect(arguments['id'], startsWith('comic-cover:'));
      expect(arguments['imageBytes'], bytes);
      expect(arguments['animate'], isFalse);
      expect(arguments['startRect'], <double>[
        150 * dpr,
        325 * dpr,
        100 * dpr,
        150 * dpr,
      ]);
      expect(arguments['endRect'], <double>[
        100 * dpr,
        250 * dpr,
        200 * dpr,
        300 * dpr,
      ]);
      expect(arguments['startRadius'], 8 * dpr);
      expect(arguments['endRadius'], 8 * dpr);

      expect(
        find.byKey(const ValueKey('miuix-cover-native-overlay-active')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('miuix-comic-cover-flight-shuttle')),
        findsNothing,
      );

      await tester.pump(const Duration(milliseconds: 80));
      final progressCalls = calls
          .where((c) => c.method == 'updateProgress')
          .toList();
      expect(progressCalls, isNotEmpty);
      expect((progressCalls.last.arguments as Map)['id'], arguments['id']);

      await tester.pumpAndSettle();
      final finish = calls.where((c) => c.method == 'finish').toList();
      expect(finish, hasLength(1));
      expect((finish.single.arguments as Map)['id'], arguments['id']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'cover flight keeps the Flutter shuttle when the host declines',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      messenger.setMockMethodCallHandler(sharedViewChannel, (call) async {
        calls.add(call);
        if (call.method == 'open') return false;
        return true;
      });
      final provider = MemoryImage(bytes);

      await tester.pumpWidget(buildApp(provider));
      await tester.pump();
      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      await tester.pump(const Duration(milliseconds: 32));

      expect(calls.where((c) => c.method == 'open'), isNotEmpty);
      expect(
        find.byKey(const ValueKey('miuix-comic-cover-flight-shuttle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('miuix-cover-native-overlay-active')),
        findsNothing,
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
