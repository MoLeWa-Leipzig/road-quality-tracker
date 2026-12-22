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

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/main.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/workflow_harness.dart';

class _UnavailableService extends WorkflowService {
  @override
  Future<bool> isRunning() async => false;
}

void main() {
  test(
    'tracker disposal is safe before initialization and can be repeated',
    () {
      final tracker = RunTracker.create(QuietLogger());
      tracker.dispose();
      tracker.dispose();
    },
  );

  testWidgets('tracking waits for both sensors after the startup timeout', (
    tester,
  ) async {
    final inputs = WorkflowInputs()..install();
    final tracker = RunTracker.create(QuietLogger());
    final starting = tracker.init();
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await starting;
    expect(tracker.isReady.value, isFalse);

    await inputs.emit(WorkflowInputs.locationStream, {
      'latitude': 0.001,
      'longitude': 0.002,
      'speed': 10.0,
    });
    await tester.pump();
    expect(tracker.isReady.value, isFalse);

    await inputs.emit(WorkflowInputs.accelerationStream, [3.0, 4.0, 0.0, 0.0]);
    await tester.pump();
    expect(tracker.isReady.value, isTrue);
    tracker.dispose();
    await tester.pump();
  });

  testWidgets('labeling waits for a complete GPS fix even after 30 seconds', (
    tester,
  ) async {
    final inputs = WorkflowInputs()..install();
    final controller = LabelingController();
    final starting = controller.init();
    await pumpIo(tester, () => starting);
    await tester.pump(const Duration(seconds: 31));

    await inputs.emit(WorkflowInputs.locationStream, {'latitude': 0.001});
    await tester.pump();
    expect(controller.isReady.value, isFalse);
    await inputs.emit(WorkflowInputs.locationStream, {
      'latitude': 0.001,
      'longitude': 0.002,
    });
    await tester.pump();
    expect(controller.isReady.value, isTrue);
    await pumpIo(tester, controller.dispose);
  });

  testWidgets(
    'tracker initialization shares subscriptions across repeated entry',
    (tester) async {
      final inputs = WorkflowInputs()..install();
      final cancels = <String>[];
      for (final channel in [
        WorkflowInputs.locationStream,
        WorkflowInputs.accelerationStream,
        WorkflowInputs.rotationStream,
      ]) {
        inputs.messenger.setMockMethodCallHandler(MethodChannel(channel), (
          call,
        ) async {
          if (call.method == 'cancel') cancels.add(channel);
          return null;
        });
      }
      final tracker = RunTracker.create(QuietLogger());
      var locations = 0;
      tracker.currentRawLocation.addListener(() => locations++);
      final first = tracker.init();
      final second = tracker.init();
      await tester.pump();
      await inputs.sample(tester);
      await Future.wait([first, second]);
      expect(tracker.isReady.value, isTrue);
      expect(locations, 1);
      tracker.dispose();
      await tester.pump();
      expect(
        cancels,
        unorderedEquals([
          WorkflowInputs.locationStream,
          WorkflowInputs.accelerationStream,
          WorkflowInputs.rotationStream,
        ]),
      );
    },
  );

  testWidgets(
    'disposal during a location permission check starts no subscriptions',
    (tester) async {
      final inputs = WorkflowInputs()..install();
      final enabled = Completer<int>();
      inputs.messenger.setMockMethodCallHandler(
        const MethodChannel('lyokone/location'),
        (call) async {
          if (call.method == 'serviceEnabled') return enabled.future;
          throw StateError('Native setup continued after disposal');
        },
      );
      final tracker = RunTracker.create(QuietLogger());
      final starting = tracker.init();
      await tester.pump();
      tracker.dispose();
      enabled.complete(1);
      await tester.pump();
      await starting;
      expect(tracker.isReady.value, isFalse);
    },
  );

  testWidgets('labeling stays unready when disposed before the first GPS fix', (
    tester,
  ) async {
    WorkflowInputs().install();
    final controller = LabelingController();
    final starting = controller.init();
    await pumpIo(tester, () => starting);
    final disposing = controller.dispose();
    await pumpIo(tester, () => disposing);
    expect(controller.isReady.value, isFalse);
  });

  testWidgets(
    'background service readiness timeout releases its periodic poll',
    (tester) async {
      final ready = startServiceAndWait(_UnavailableService());
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      await ready;
    },
  );
}
