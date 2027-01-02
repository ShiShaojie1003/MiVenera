import 'dart:ui' show PlatformDispatcher, Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/android_native_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sharedViewChannel = MethodChannel('venera/android_shared_view');
  const capabilitiesChannel = MethodChannel('venera/android_capabilities');
  const xiaomiChannel = MethodChannel('venera/xiaomi_capabilities');

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void mock(
    MethodChannel channel,
    Future<Object?>? Function(MethodCall call)? handler,
  ) {
    messenger.setMockMethodCallHandler(channel, handler);
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    mock(sharedViewChannel, null);
    mock(capabilitiesChannel, null);
    mock(xiaomiChannel, null);
    AndroidNativeBridge.debugSetCapabilitySnapshot(
      AndroidCapabilitySnapshot.empty,
    );
    AndroidNativeBridge.resetSharedViewStats();
  });

  test('capability snapshot is fetched once and refreshed on demand', () async {
    var calls = 0;
    mock(capabilitiesChannel, (call) async {
      calls++;
      expect(call.method, 'get');
      return <String, Object?>{
        'sdkInt': 35,
        'manufacturer': 'Xiaomi',
        'model': '23127PN0CC',
        'refreshRate': 120.0,
        'supportsPredictiveBack': true,
        'supportsNativeSharedViewFallback': true,
        'sharedViewKitPresent': false,
        'supportsFrameMetrics': true,
        'miPushSdkPresent': false,
      };
    });

    final first = await AndroidNativeBridge.ensureCapabilities();
    final second = await AndroidNativeBridge.ensureCapabilities();
    expect(calls, 1);
    expect(identical(first, second), isTrue);
    expect(first.sdkInt, 35);
    expect(first.refreshRate, 120.0);
    expect(first.supportsFrameMetrics, isTrue);
    expect(first.nativeSharedViewFallback, isTrue);
    expect(AndroidNativeBridge.capabilitySnapshot.sdkInt, 35);

    final refreshed = await AndroidNativeBridge.refreshCapabilities();
    expect(calls, 2);
    expect(refreshed.sdkInt, 35);
  });

  test('capability snapshot stays empty on non-Android targets', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    var called = false;
    mock(capabilitiesChannel, (call) async {
      called = true;
      return <String, Object?>{'sdkInt': 35};
    });
    final snapshot = await AndroidNativeBridge.refreshCapabilities();
    expect(called, isFalse);
    expect(snapshot.isLoaded, isFalse);
    expect(snapshot.nativeSharedViewFallback, isFalse);
  });

  test('non-Android targets never touch the native channels', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    var called = false;
    for (final channel in [
      sharedViewChannel,
      capabilitiesChannel,
      xiaomiChannel,
    ]) {
      mock(channel, (call) async {
        called = true;
        return null;
      });
    }

    expect(AndroidNativeBridge.isAndroid, isFalse);
    expect(await AndroidNativeBridge.capabilities(), isEmpty);
    expect(await AndroidNativeBridge.requestAnimationRefreshRate(), isFalse);
    expect(await AndroidNativeBridge.isSharedViewAvailable(), isFalse);
    expect(
      await AndroidNativeBridge.openSharedView(
        startRect: const Rect.fromLTWH(0, 0, 10, 10),
        endRect: const Rect.fromLTWH(0, 0, 20, 20),
      ),
      isNull,
    );
    final xiaomi = await AndroidNativeBridge.xiaomiCapabilities();
    expect(xiaomi.miPushSdkPresent, isFalse);
    expect(xiaomi.xiaomiAccountSdkPresent, isFalse);
    expect(xiaomi.cloudKitSdkPresent, isFalse);
    expect(xiaomi.credentialsConfigured, isFalse);
    expect(xiaomi.requiresDeveloperAccount, isTrue);
    expect(xiaomi.usesFallback, isTrue);
    expect(called, isFalse);
  });

  test('capabilities returns the native map and tolerates failures', () async {
    mock(capabilitiesChannel, (call) async {
      expect(call.method, 'get');
      return <String, Object?>{
        'sdkInt': 35,
        'manufacturer': 'Xiaomi',
        'model': '23127PN0CC',
        'refreshRate': 120.0,
        'supportsPredictiveBack': true,
        'supportsNativeSharedViewFallback': true,
        'sharedViewKitPresent': false,
      };
    });
    final caps = await AndroidNativeBridge.capabilities();
    expect(caps['sdkInt'], 35);
    expect(caps['manufacturer'], 'Xiaomi');
    expect(caps['refreshRate'], 120.0);
    expect(caps['supportsPredictiveBack'], isTrue);

    mock(capabilitiesChannel, (call) async {
      throw PlatformException(code: 'ROM_REJECTED');
    });
    expect(await AndroidNativeBridge.capabilities(), isEmpty);

    // No handler installed at all: MissingPluginException is swallowed too.
    mock(capabilitiesChannel, null);
    expect(await AndroidNativeBridge.capabilities(), isEmpty);
  });

  test('requestAnimationRefreshRate forwards an optional rate', () async {
    final calls = <MethodCall>[];
    mock(capabilitiesChannel, (call) async {
      calls.add(call);
      return true;
    });

    expect(await AndroidNativeBridge.requestAnimationRefreshRate(), isTrue);
    expect(calls.single.method, 'requestAnimationRefreshRate');
    expect(calls.single.arguments, isNull);

    expect(await AndroidNativeBridge.requestAnimationRefreshRate(90.0), isTrue);
    expect(calls.last.arguments, <String, Object?>{'rate': 90.0});

    mock(capabilitiesChannel, (call) async => false);
    expect(await AndroidNativeBridge.requestAnimationRefreshRate(120), isFalse);

    mock(capabilitiesChannel, (call) async {
      throw PlatformException(code: 'UNSUPPORTED');
    });
    expect(await AndroidNativeBridge.requestAnimationRefreshRate(), isFalse);
  });

  test(
    'search back overlay registers and clears through capabilities',
    () async {
      final calls = <MethodCall>[];
      mock(capabilitiesChannel, (call) async {
        calls.add(call);
        return true;
      });

      expect(await AndroidNativeBridge.setSearchBackOverlay(true), isTrue);
      expect(calls.last.method, 'setBackGestureOverlay');
      expect(calls.last.arguments, <String, Object?>{'enabled': true});

      expect(await AndroidNativeBridge.setSearchBackOverlay(false), isTrue);
      expect(calls.last.method, 'setBackGestureOverlay');
      expect(calls.last.arguments, <String, Object?>{'enabled': false});

      mock(capabilitiesChannel, (call) async {
        throw PlatformException(code: 'UNSUPPORTED');
      });
      expect(await AndroidNativeBridge.setSearchBackOverlay(true), isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(await AndroidNativeBridge.setSearchBackOverlay(true), isFalse);
    },
  );

  test('xiaomiCapabilities parses probe flags and falls back safely', () async {
    mock(xiaomiChannel, (call) async {
      expect(call.method, 'get');
      return <String, Object?>{
        'miPushSdkPresent': true,
        'xiaomiAccountSdkPresent': true,
        'cloudKitSdkPresent': true,
        'credentialsConfigured': false,
        'requiresDeveloperAccount': true,
        'usesFallback': false,
      };
    });
    final present = await AndroidNativeBridge.xiaomiCapabilities();
    expect(present.miPushSdkPresent, isTrue);
    expect(present.xiaomiAccountSdkPresent, isTrue);
    expect(present.cloudKitSdkPresent, isTrue);
    expect(present.credentialsConfigured, isFalse);
    expect(present.requiresDeveloperAccount, isTrue);
    expect(present.usesFallback, isFalse);

    mock(xiaomiChannel, (call) async => <String, Object?>{});
    final empty = await AndroidNativeBridge.xiaomiCapabilities();
    expect(empty.miPushSdkPresent, isFalse);
    expect(empty.requiresDeveloperAccount, isTrue);
    expect(empty.usesFallback, isTrue);

    mock(xiaomiChannel, (call) async {
      throw PlatformException(code: 'ERROR');
    });
    final failed = await AndroidNativeBridge.xiaomiCapabilities();
    expect(failed.usesFallback, isTrue);
  });

  test('isSharedViewAvailable returns native availability or false', () async {
    mock(sharedViewChannel, (call) async {
      expect(call.method, 'isAvailable');
      return true;
    });
    expect(await AndroidNativeBridge.isSharedViewAvailable(), isTrue);

    mock(sharedViewChannel, (call) async => false);
    expect(await AndroidNativeBridge.isSharedViewAvailable(), isFalse);

    mock(sharedViewChannel, (call) async {
      throw PlatformException(code: 'ERROR');
    });
    expect(await AndroidNativeBridge.isSharedViewAvailable(), isFalse);
  });

  test('openSharedView converts logical pixels to physical pixels', () async {
    MethodCall? captured;
    mock(sharedViewChannel, (call) async {
      captured = call;
      return true;
    });
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    final session = await AndroidNativeBridge.openSharedView(
      id: 'comic-cover:ship-1',
      startRect: const Rect.fromLTWH(10, 20, 30, 40),
      endRect: const Rect.fromLTWH(0, 5, 200, 300),
      startRadius: 8,
      endRadius: 14,
      progress: 0.25,
      durationMs: 360,
      backgroundColor: 0xFF000000,
      imageBytes: bytes,
      animate: true,
      devicePixelRatio: 2,
    );
    expect(session, isNotNull);
    expect(session!.isClosed, isFalse);

    expect(captured!.method, 'open');
    final arguments = Map<String, Object?>.from(captured!.arguments as Map);
    expect(arguments['id'], 'comic-cover:ship-1');
    expect(arguments['startRect'], <double>[20, 40, 60, 80]);
    expect(arguments['endRect'], <double>[0, 10, 400, 600]);
    expect(arguments['startRadius'], 16);
    expect(arguments['endRadius'], 28);
    expect(arguments['progress'], 0.25);
    expect(arguments['durationMs'], 360);
    expect(arguments['backgroundColor'], 0xFF000000);
    expect(arguments['animate'], isTrue);
    expect(arguments['imageBytes'], bytes);
  });

  test('openSharedView clamps progress and omits absent image bytes', () async {
    MethodCall? captured;
    mock(sharedViewChannel, (call) async {
      captured = call;
      return true;
    });
    final defaultDpr =
        PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;
    await AndroidNativeBridge.openSharedView(
      startRect: const Rect.fromLTWH(1, 2, 3, 4),
      endRect: const Rect.fromLTWH(5, 6, 7, 8),
      progress: 3,
    );
    final arguments = Map<String, Object?>.from(captured!.arguments as Map);
    expect(arguments.containsKey('imageBytes'), isFalse);
    expect(arguments['id'], isA<String>());
    expect((arguments['id'] as String).isNotEmpty, isTrue);
    expect(arguments['progress'], 1.0);
    expect(arguments['animate'], isFalse);
    expect(arguments['startRect'], <double>[
      1 * defaultDpr,
      2 * defaultDpr,
      3 * defaultDpr,
      4 * defaultDpr,
    ]);
  });

  test('openSharedView returns null when the native host declines', () async {
    final start = const Rect.fromLTWH(0, 0, 10, 10);
    final end = const Rect.fromLTWH(0, 0, 100, 100);

    mock(sharedViewChannel, (call) async => false);
    expect(
      await AndroidNativeBridge.openSharedView(startRect: start, endRect: end),
      isNull,
    );

    mock(sharedViewChannel, (call) async {
      throw PlatformException(code: 'INVALID_ARGUMENT');
    });
    expect(
      await AndroidNativeBridge.openSharedView(startRect: start, endRect: end),
      isNull,
    );

    // No handler: MissingPluginException must also degrade to Flutter fallback.
    mock(sharedViewChannel, null);
    expect(
      await AndroidNativeBridge.openSharedView(startRect: start, endRect: end),
      isNull,
    );
  });

  test('session drives progress, finish and ignores stale calls', () async {
    final calls = <MethodCall>[];
    mock(sharedViewChannel, (call) async {
      calls.add(call);
      return true;
    });
    final session = (await AndroidNativeBridge.openSharedView(
      id: 'comic-cover:progress',
      startRect: const Rect.fromLTWH(0, 0, 10, 10),
      endRect: const Rect.fromLTWH(0, 0, 100, 100),
      devicePixelRatio: 1,
    ))!;
    calls.clear();

    await session.updateProgress(-0.5);
    await session.updateProgress(0.75);
    await session.updateProgress(4);
    expect(calls.map((c) => c.method), [
      'updateProgress',
      'updateProgress',
      'updateProgress',
    ]);
    expect(calls[0].arguments, <String, Object?>{
      'id': 'comic-cover:progress',
      'progress': 0.0,
    });
    expect(calls[1].arguments, <String, Object?>{
      'id': 'comic-cover:progress',
      'progress': 0.75,
    });
    expect(calls[2].arguments, <String, Object?>{
      'id': 'comic-cover:progress',
      'progress': 1.0,
    });

    calls.clear();
    await session.finish(durationMs: 240);
    expect(session.isClosed, isTrue);
    expect(calls.single.method, 'finish');
    expect(calls.single.arguments, <String, Object?>{
      'id': 'comic-cover:progress',
      'durationMs': 240,
    });

    // After a terminal call the handle is inert, even for close().
    calls.clear();
    await session.updateProgress(0.5);
    await session.finish();
    await session.cancel();
    await session.close();
    expect(calls, isEmpty);
  });

  test('session cancel and close are terminal and distinct', () async {
    final calls = <MethodCall>[];
    mock(sharedViewChannel, (call) async {
      calls.add(call);
      return true;
    });
    Future<AndroidSharedViewSession> open() async =>
        (await AndroidNativeBridge.openSharedView(
          startRect: const Rect.fromLTWH(0, 0, 10, 10),
          endRect: const Rect.fromLTWH(0, 0, 100, 100),
          devicePixelRatio: 1,
        ))!;

    final cancelled = await open();
    calls.clear();
    await cancelled.cancel(durationMs: 160);
    expect(cancelled.isClosed, isTrue);
    expect(calls.single.method, 'cancel');
    expect(calls.single.arguments, <String, Object?>{
      'id': cancelled.id,
      'durationMs': 160,
    });
    calls.clear();
    await cancelled.close();
    expect(calls, isEmpty);

    final closed = await open();
    calls.clear();
    await closed.close();
    expect(closed.isClosed, isTrue);
    expect(calls.single.method, 'close');
    expect(calls.single.arguments, <String, Object?>{'id': closed.id});
    calls.clear();
    await closed.cancel();
    expect(calls, isEmpty);
  });

  test(
    'shared view counters track accepted, rejected and lifecycle calls',
    () async {
      AndroidNativeBridge.resetSharedViewStats();
      mock(sharedViewChannel, (call) async {
        if (call.method == 'open') {
          final args = Map<String, Object?>.from(call.arguments as Map);
          return args['id'] != 'rejected';
        }
        return true;
      });
      final session = (await AndroidNativeBridge.openSharedView(
        id: 'accepted',
        startRect: const Rect.fromLTWH(0, 0, 10, 10),
        endRect: const Rect.fromLTWH(0, 0, 100, 100),
        devicePixelRatio: 1,
      ))!;
      await session.updateProgress(0.5);
      await session.finish();
      expect(
        await AndroidNativeBridge.openSharedView(
          id: 'rejected',
          startRect: const Rect.fromLTWH(0, 0, 10, 10),
          endRect: const Rect.fromLTWH(0, 0, 100, 100),
          devicePixelRatio: 1,
        ),
        isNull,
      );
      final stats = AndroidNativeBridge.sharedViewStats;
      expect(stats.openAttempts, 2);
      expect(stats.openSuccesses, 1);
      expect(stats.openFailures, 1);
      expect(stats.progressCalls, 1);
      expect(stats.finishCalls, 1);
      expect(stats.cancelCalls, 0);
      expect(stats.closeCalls, 0);
    },
  );

  test(
    'opening a new shared view closes the previous active one first',
    () async {
      final calls = <String>[];
      mock(sharedViewChannel, (call) async {
        calls.add('${call.method}:${(call.arguments as Map?)?['id']}');
        return call.method == 'open' ? true : null;
      });
      final first = (await AndroidNativeBridge.openSharedView(
        id: 'flight:1',
        startRect: const Rect.fromLTWH(0, 0, 10, 10),
        endRect: const Rect.fromLTWH(0, 0, 100, 100),
        devicePixelRatio: 1,
      ))!;
      calls.clear();
      final second = (await AndroidNativeBridge.openSharedView(
        id: 'flight:2',
        startRect: const Rect.fromLTWH(0, 0, 10, 10),
        endRect: const Rect.fromLTWH(0, 0, 100, 100),
        devicePixelRatio: 1,
      ))!;
      expect(first.isClosed, isTrue);
      expect(second.isClosed, isFalse);
      expect(calls, <String>['close:flight:1', 'open:flight:2']);
    },
  );

  test(
    'session swallows channel failures so Flutter keeps animating',
    () async {
      mock(sharedViewChannel, (call) async {
        if (call.method == 'open') return true;
        throw PlatformException(code: 'HOST_GONE');
      });
      final session = (await AndroidNativeBridge.openSharedView(
        startRect: const Rect.fromLTWH(0, 0, 10, 10),
        endRect: const Rect.fromLTWH(0, 0, 100, 100),
        devicePixelRatio: 1,
      ))!;

      await expectLater(session.updateProgress(0.4), completes);
      await expectLater(session.finish(), completes);
      expect(session.isClosed, isTrue);

      mock(sharedViewChannel, (call) async {
        if (call.method == 'open') return true;
        throw MissingPluginException();
      });
      final second = (await AndroidNativeBridge.openSharedView(
        startRect: const Rect.fromLTWH(0, 0, 10, 10),
        endRect: const Rect.fromLTWH(0, 0, 100, 100),
        devicePixelRatio: 1,
      ))!;
      await expectLater(second.cancel(), completes);
      await expectLater(second.close(), completes);
      expect(second.isClosed, isTrue);
    },
  );
}
