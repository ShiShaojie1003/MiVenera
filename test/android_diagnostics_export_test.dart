import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/android_native_bridge.dart';
import 'package:venera/foundation/android_performance_diagnostics.dart';
import 'package:venera/foundation/diagnostics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const capabilitiesChannel = MethodChannel('venera/android_capabilities');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(capabilitiesChannel, null);
    AndroidNativeBridge.debugSetCapabilitySnapshot(
      AndroidCapabilitySnapshot.empty,
    );
    AndroidNativeBridge.resetSharedViewStats();
  });

  test('diagnostics report includes native motion and frame metrics', () {
    final report = DiagnosticsReport.build(
      appVersion: '3.5.2',
      platform: 'android 16 (android_arm64)',
      device: 'Acme Phone',
      androidDiagnostics: <String, Object?>{
        'backend': 'native_fallback',
        'diagnosticsEnabled': true,
        'running': true,
        'elapsedSeconds': 74.5,
        'capabilities': <String, Object?>{
          'sdkInt': 36,
          'refreshRate': 120.0,
          'predictiveBack': true,
          'nativeSharedViewFallback': true,
          'vendorSharedViewKit': false,
          'supportsFrameMetrics': true,
          'miPushSdkPresent': false,
        },
        'sharedView': <String, Object?>{
          'openAttempts': 3,
          'openSuccesses': 2,
          'openFailures': 1,
          'progressCalls': 42,
          'finishCalls': 2,
          'cancelCalls': 1,
          'closeCalls': 0,
        },
        'flutter': <String, Object?>{
          'frames': 180,
          'dropped': 4,
          'over2x': 1,
          'avgBuildMs': 2.31,
          'avgRasterMs': 4.12,
          'avgTotalMs': 7.5,
          'maxBuildMs': 12.4,
          'maxRasterMs': 18.2,
          'maxTotalMs': 21.0,
        },
        'imageCache': <String, Object?>{
          'liveCount': 9,
          'pendingCount': 1,
          'currentSize': 24,
          'currentSizeBytes': 25165824,
          'nativeBytesHits': 7,
          'nativeBytesMisses': 2,
          'nativeBytesHitRate': 0.777,
          'nativeBytesEntries': 5,
          'nativeBytesTotalBytes': 524288,
        },
        'android': <String, Object?>{
          'supported': true,
          'enabled': true,
          'refreshRate': 120.0,
          'frameCount': 300,
          'jankyFrames': 4,
          'janky2xFrames': 1,
          'avgTotalDurationMs': 8.4,
          'maxTotalDurationMs': 24.1,
          'lastIntendedVsyncNs': 1000,
          'lastVsyncNs': 2000,
          'currentMemoryBytes': 209715200,
          'peakMemoryBytes': 241172480,
          'maxMemoryBytes': 536870912,
        },
      },
      now: DateTime(2027, 1, 2, 12),
    );

    expect(report, contains('== Android native motion & frame diagnostics =='));
    expect(report, contains('Backend: native_fallback'));
    expect(report, contains('Collection: running (setting on) elapsed=74.5s'));
    expect(
      report,
      contains(
        'Capabilities: sdk=36 refreshRate=120.0 predictiveBack=true '
        'nativeSharedViewFallback=true vendorSharedViewKit=false '
        'frameMetrics=true miPush=false',
      ),
    );
    expect(
      report,
      contains(
        'Shared view: open=3 ok=2 fail=1 progress=42 finish=2 cancel=1 close=0',
      ),
    );
    expect(
      report,
      contains(
        'Image bytes cache: hits=7 misses=2 hitRate=0.78 entries=5 bytes=524288',
      ),
    );
    expect(
      report,
      contains(
        'Flutter frame timing: frames=180 dropped=4 over2x=1 '
        'avgBuildMs=2.31 avgRasterMs=4.12 avgTotalMs=7.50 '
        'maxBuildMs=12.40 maxRasterMs=18.20 maxTotalMs=21.00',
      ),
    );
    expect(
      report,
      contains(
        'Android FrameMetrics: supported=true enabled=true rate=120.0 '
        'frames=300 janky=4 janky2x=1 avgTotalMs=8.40 maxTotalMs=24.10',
      ),
    );
    expect(
      report,
      contains('Native memory: current=200.0MiB peak=230.0MiB max=512.0MiB'),
    );
    expect(
      report,
      contains(
        'Flutter image cache: live=9 pending=1 entries=24 bytes=25165824',
      ),
    );
  });

  test(
    'performance snapshot includes motion backend, counters and metrics',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidNativeBridge.debugSetCapabilitySnapshot(
        const AndroidCapabilitySnapshot(
          sdkInt: 36,
          refreshRate: 120,
          predictiveBack: true,
          nativeSharedViewFallback: true,
          vendorSharedViewKitPresent: false,
          miPushSdkPresent: false,
          supportsFrameMetrics: true,
        ),
      );
      messenger.setMockMethodCallHandler(capabilitiesChannel, (call) async {
        if (call.method == 'setFrameMetricsEnabled') return true;
        if (call.method == 'getFrameMetrics') {
          return <String, Object?>{
            'supported': true,
            'enabled': true,
            'frameCount': 10,
            'jankyFrames': 1,
            'avgTotalDurationMs': 8.0,
            'maxTotalDurationMs': 16.0,
            'lastIntendedVsyncNs': 1,
            'lastVsyncNs': 2,
            'currentMemoryBytes': 1024,
            'peakMemoryBytes': 2048,
            'maxMemoryBytes': 4096,
          };
        }
        return null;
      });
      AndroidPerformanceDiagnostics.instance.start();
      addTearDown(AndroidPerformanceDiagnostics.instance.stop);
      final snapshot = await AndroidPerformanceDiagnostics.instance.snapshot();
      expect(snapshot['backend'], 'flutter_only');
      expect(snapshot['running'], isTrue);
      expect(snapshot['sharedView'], isA<Map>());
      expect((snapshot['flutter'] as Map)['frames'], 0);
      expect((snapshot['flutter'] as Map)['over2x'], 0);
      expect((snapshot['capabilities'] as Map)['refreshRate'], 120.0);
      expect((snapshot['android'] as Map)['jankyFrames'], 1);
    },
  );
}
