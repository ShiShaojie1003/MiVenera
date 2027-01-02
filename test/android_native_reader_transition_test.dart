import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/android_motion_config.dart';
import 'package:venera/foundation/android_native_bridge.dart';
import 'package:venera/theme/miuix/miuix_reader_cover_transition.dart';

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
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(sharedViewChannel, (call) async {
      calls.add(call);
      if (call.method == 'open') return true;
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

  testWidgets(
    'reader expansion drives the Android shared view and fades its cover',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      final provider = MemoryImage(bytes);
      final dpr =
          PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;
      const sourceRect = Rect.fromLTWH(24, 60, 80, 120);
      final transition = MiuixReaderCoverPageTransitionsBuilder(
        sourceRect: sourceRect,
        sourceRadius: 14,
        coverImage: provider,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      PageRouteBuilder<void>(
                        transitionDuration: const Duration(milliseconds: 320),
                        reverseTransitionDuration: const Duration(
                          milliseconds: 260,
                        ),
                        pageBuilder: (_, _, _) => const Scaffold(
                          body: Center(child: Text('reader-content')),
                        ),
                        transitionsBuilder:
                            (transitionContext, animation, secondary, child) {
                              final route =
                                  ModalRoute.of(transitionContext)
                                      as PageRoute<void>;
                              return transition.buildTransitions(
                                route,
                                transitionContext,
                                animation,
                                secondary,
                                child,
                              );
                            },
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      await tester.pump(const Duration(milliseconds: 32));

      final open = calls.where((c) => c.method == 'open').toList();
      expect(open, hasLength(1));
      final arguments = Map<String, Object?>.from(open.single.arguments as Map);
      expect(arguments['id'], startsWith('reader-expand:'));
      expect(arguments['imageBytes'], bytes);
      expect(arguments['fadeOutStart'], 0.0);
      expect(arguments['fadeOutEnd'], 0.76);
      expect(arguments['startRadius'], 14 * dpr);
      expect(arguments['endRadius'], 0.0);
      expect(
        arguments['startRect'],
        <double>[
          sourceRect.left * dpr,
          sourceRect.top * dpr,
          sourceRect.width * dpr,
          sourceRect.height * dpr,
        ],
      );
      expect(
        arguments['endRect'],
        <double>[0, 0, 400 * dpr, 800 * dpr],
      );

      expect(
        find.byKey(const ValueKey('miuix-reader-cover-flight')),
        findsNothing,
      );
      expect(find.text('reader-content'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 80));
      final progressCalls =
          calls.where((c) => c.method == 'updateProgress').toList();
      expect(progressCalls, isNotEmpty);

      await tester.pumpAndSettle();
      final finish = calls.where((c) => c.method == 'finish').toList();
      expect(finish, hasLength(1));
      expect((finish.single.arguments as Map)['id'], arguments['id']);
      expect(find.text('reader-content'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
