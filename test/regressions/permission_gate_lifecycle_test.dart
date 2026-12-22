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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:road_quality_tracker/pages/permission_gate.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/workflow_harness.dart';

Widget gate(WidgetTester tester, {double textScale = 1}) {
  final logger = QuietLogger();
  final tracker = RunTracker.create(logger);
  final controller = LabelingController();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    tracker.dispose();
    await controller.dispose();
  });
  return testApp(
    PermissionGate(
      backgroundService: UnusedBackgroundService(),
      runLogger: logger,
      runTracker: tracker,
      labelingController: controller,
    ),
    textScale: textScale,
  );
}

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  testWidgets(
    'permission action is reachable on a small screen with large text',
    (tester) async {
      await configureView(tester);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpWidget(gate(tester, textScale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final action = find.text('Ask for permissions');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
    },
  );

  for (final startedOnResume in [false, true]) {
    testWidgets(
      'permission check started by ${startedOnResume ? "resume" : "button"} ignores repeated resumes and allows retry',
      (tester) async {
        await configureView(tester);
        final reply = Completer<Map<int, int>>();
        var locationChecks = 0;
        var requests = 0;
        const channel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'checkPermissionStatus') {
            if (call.arguments == Permission.location.value) {
              locationChecks++;
              return PermissionStatus.denied.index;
            }
            if (call.arguments == Permission.notification.value) {
              return PermissionStatus.granted.index;
            }
            if (call.arguments == Permission.ignoreBatteryOptimizations.value) {
              return PermissionStatus.denied.index;
            }
          }
          if (call.method == 'requestPermissions') {
            expect(call.arguments, [Permission.location.value]);
            requests++;
            return reply.future;
          }
          throw StateError('Unexpected permission operation: ${call.method}');
        });
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          if (!reply.isCompleted) {
            reply.complete({
              Permission.location.value: PermissionStatus.denied.index,
            });
          }
          await tester.pump(const Duration(seconds: 1));
          messenger.setMockMethodCallHandler(channel, null);
        });

        Future<void> resumeApp() async {
          for (final state in ['inactive', 'resumed']) {
            await messenger.handlePlatformMessage(
              SystemChannels.lifecycle.name,
              const StringCodec().encodeMessage('AppLifecycleState.$state'),
              (_) {},
            );
          }
          await tester.pump();
        }

        await tester.pumpWidget(gate(tester));
        await tester.pumpAndSettle();
        if (startedOnResume) {
          await resumeApp();
        } else {
          await tester.tap(find.text('Ask for permissions'));
          await tester.pump();
        }
        expect(requests, 1);
        expect(locationChecks, 1);

        await resumeApp();
        await resumeApp();
        expect(locationChecks, 1);
        expect(requests, 1);

        reply.complete({
          Permission.location.value: PermissionStatus.denied.index,
        });
        await tester.pumpAndSettle();
        expect(find.text('Battery optimisation'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Retry permissions'), findsOneWidget);
        expect(Hive.box('settings').get('permission_continueAnyway2'), isNull);

        await tester.tap(find.text('Retry permissions'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Battery optimisation'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(locationChecks, 2);
        expect(requests, 2);
        expect(find.text('Retry permissions'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final leavePage in [false, true]) {
    testWidgets(
      'permission reply ${leavePage ? "after leaving" : "while mounted"}',
      (tester) async {
        await configureView(tester);
        final reply = Completer<int>();
        var batteryChecks = 0;
        var requests = 0;
        const channel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'checkPermissionStatus') {
            if (call.arguments == Permission.location.value) {
              return PermissionStatus.denied.index;
            }
            if (call.arguments == Permission.notification.value) {
              return PermissionStatus.granted.index;
            }
            if (call.arguments == Permission.ignoreBatteryOptimizations.value) {
              batteryChecks++;
              return batteryChecks == 2
                  ? reply.future
                  : PermissionStatus.granted.index;
            }
          }
          if (call.method == 'requestPermissions') {
            expect(call.arguments, [Permission.location.value]);
            requests++;
            return {Permission.location.value: PermissionStatus.denied.index};
          }
          throw StateError('Unexpected permission operation: ${call.method}');
        });
        addTearDown(() async {
          if (!reply.isCompleted) {
            reply.complete(PermissionStatus.granted.index);
          }
          await tester.pump();
          messenger.setMockMethodCallHandler(channel, null);
        });

        await tester.pumpWidget(gate(tester));
        await tester.pump();
        await tester.tap(find.text('Ask for permissions'));
        await tester.pump();
        expect(batteryChecks, 2);
        expect(requests, 1);
        if (leavePage) await tester.pumpWidget(const SizedBox.shrink());

        reply.complete(PermissionStatus.granted.index);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          find.text('Retry permissions'),
          leavePage ? findsNothing : findsOneWidget,
        );
        expect(Hive.box('settings').get('permission_continueAnyway2'), isNull);
      },
    );
  }
}
