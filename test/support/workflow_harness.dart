// Copyright 2026 Universität Leipzig
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/pages/home_page.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import 'ui_harness.dart';
export 'ui_harness.dart';

class WorkflowService implements FlutterBackgroundService {
  final commands = <String>[];
  @override
  Future<bool> startService() async => true;
  @override
  void invoke(String method, [Map<String, dynamic>? arg]) {
    if (!['startAsForeground', 'stopForeground'].contains(method)) {
      throw StateError('Unexpected service request: $method');
    }
    commands.add(method);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(
        'Unexpected service operation: ${invocation.memberName}',
      );
}

// Simulate native method/event messages, not controller/start/save behavior.
class WorkflowInputs {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  static const locationStream = 'lyokone/locationstream';
  static const accelerationStream =
      'dev.fluttercommunity.plus/sensors/accelerometer';
  static const rotationStream = 'rotation_vector_channel';

  void install() {
    messenger.setMockMethodCallHandler(
      const MethodChannel('lyokone/location'),
      (call) async {
        switch (call.method) {
          case 'serviceEnabled':
          case 'hasPermission':
          case 'changeSettings':
            return 1;
          default:
            throw StateError('Unexpected location operation: ${call.method}');
        }
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/sensors/method'),
      (call) async {
        if (call.method != 'setAccelerationSamplingPeriod') {
          throw StateError('Unexpected sensor setting: ${call.method}');
        }
        return null;
      },
    );
    for (final channel in [
      locationStream,
      accelerationStream,
      rotationStream,
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
        if (!['listen', 'cancel'].contains(call.method)) {
          throw StateError('Unexpected stream request: ${call.method}');
        }
        return null;
      });
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (call) async {
        if (call.method != 'getAll') {
          throw StateError('Unexpected package operation: ${call.method}');
        }
        return {
          'appName': 'Synthetic app',
          'packageName': 'baseline.invalid',
          'version': '1.0.0',
          'buildNumber': '11',
          'buildSignature': '',
        };
      },
    );
  }

  Future<void> emit(String channel, Object value) async {
    await messenger.handlePlatformMessage(
      channel,
      const StandardMethodCodec().encodeSuccessEnvelope(value),
      null,
    );
  }

  Future<void> sample(
    WidgetTester tester, {
    double latitude = 0.001,
    double longitude = 0.002,
  }) async {
    await emit(rotationStream, [0.0, 0.0, 0.0, 1.0]);
    await emit(accelerationStream, [
      3.0,
      4.0,
      0.0,
      DateTime.now().microsecondsSinceEpoch.toDouble(),
    ]);
    await emit(locationStream, {
      'latitude': latitude,
      'longitude': longitude,
      'speed': 10.0,
      'accuracy': 1.0,
      'time': DateTime.now().millisecondsSinceEpoch.toDouble(),
    });
    await tester.pump();
  }
}

class WorkflowHarness {
  final store = TestHiveStore();
  final inputs = WorkflowInputs();
  late TrackingHistoryProvider tracking;
  late LabelingHistoryProvider labeling;
  late RunLogger logger;
  late RunTracker tracker;
  late LabelingController controller;
  final service = WorkflowService();

  Future<void> open(WidgetTester tester) async {
    await configureView(tester);
    inputs.install();
    await tester.runAsync(() async {
      await store.open();
      FlutterSecureStorage.setMockInitialValues({
        'deviceHash': 'synthetic-device',
        'deviceHashVersion2': 'true',
        'sendDeviceHash': 'false',
        'sendDeviceInfo': 'false',
      });
      tracking = TrackingHistoryProvider();
      labeling = LabelingHistoryProvider();
      logger = await RunLogger.create(tracking);
      store.beforeStorageClose = logger.waitForDiagnosticChecks;
      tracker = RunTracker.create(logger);
      controller = LabelingController();
    });
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpIo(tester, () async {
        if (RunTracker.runIsActive.value && tracker.activeRun != null) {
          await tracker.endRun();
        }
        await controller.dispose();
        tracker.dispose();
        tracking.dispose();
        labeling.dispose();
        RunTracker.runIsActive.value = false;
        RunTracker.activeRunId.value = null;
        LabelingController.activeRunId.value = null;
        hasUnreviewedLogsNotifier.value = false;
        await store.close();
      });
    });
    await tester.pumpWidget(
      testApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: tracking),
            ChangeNotifierProvider.value(value: labeling),
          ],
          child: HomePage(
            backgroundService: service,
            runLogger: logger,
            runTracker: tracker,
            labelingController: controller,
          ),
        ),
      ),
    );
    await tester.pump();
    await inputs.sample(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tracker.isReady.value, isTrue);
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pump();
    await inputs.sample(tester);
    await tester.pump(const Duration(milliseconds: 150));
  }

  Future<void> startTracking(
    WidgetTester tester, {
    bool finishDelay = true,
  }) async {
    await tester.tap(find.text('Start run'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Bike'));
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Start run'),
      ),
    );
    await tester.pump();
    if (finishDelay) {
      await tester.pump(const Duration(milliseconds: 350));
      await pumpIo(tester, () async {
        await Future<void>.delayed(Duration.zero);
        await Hive.box<Run>('runs').flush();
      });
      await waitForUi(tester, find.text('End run'));
      expect(RunTracker.runIsActive.value, isTrue);
    }
  }

  Future<void> startLabeling(
    WidgetTester tester, {
    bool finishDelay = true,
  }) async {
    await tab(tester, 'Labeling');
    expect(controller.isReady.value, isTrue);
    await tester.tap(find.text('Start labeling'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    if (finishDelay) {
      await tester.pump(const Duration(milliseconds: 350));
      await pumpIo(tester, () => Hive.box<Run>('sessions').flush());
      await tester.pump();
      expect(controller.sessionActive.value, isTrue);
    }
  }
}

// Real file completions can resume application futures in widget fake time.
// Alternate real event-loop turns with frames instead of blocking that zone.
Future<T> pumpIo<T>(WidgetTester tester, Future<T> Function() operation) async {
  var finished = false;
  T? result;
  Object? error;
  StackTrace? stack;
  await tester.runAsync(() async {
    operation().then(
      (value) {
        result = value;
        finished = true;
      },
      onError: (Object e, StackTrace s) {
        error = e;
        stack = s;
        finished = true;
      },
    );
  });
  final watch = Stopwatch()..start();
  while (!finished && watch.elapsed < const Duration(seconds: 2)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  expect(
    finished,
    isTrue,
    reason: 'Real I/O did not complete within the bounded fixture wait.',
  );
  if (error != null) Error.throwWithStackTrace(error!, stack!);
  return result as T;
}

Future<void> waitForUi(WidgetTester tester, Finder finder) async {
  final watch = Stopwatch()..start();
  while (finder.evaluate().isEmpty &&
      watch.elapsed < const Duration(seconds: 2)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  expect(finder, findsOneWidget);
}
