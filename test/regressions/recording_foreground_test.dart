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

import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/recording_foreground.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/workflow_harness.dart';

class _RejectingService extends WorkflowService {
  bool rejectStart = true;

  @override
  void invoke(String method, [Map<String, dynamic>? arg]) {
    if (rejectStart && method == 'startAsForeground') {
      throw StateError('Synthetic foreground request failure');
    }
    super.invoke(method, arg);
  }
}

void main() {
  void clearSignals() {
    RunTracker.runIsActive.value = false;
    RunTracker.activeRunId.value = null;
    LabelingController.activeRunId.value = null;
  }

  setUp(clearSignals);
  tearDown(clearSignals);

  test('last cancelled start releases foreground exactly once', () {
    final service = WorkflowService();
    final start = RecordingForeground.start(service);
    start.cancel();
    start.cancel();
    expect(service.commands, ['startAsForeground', 'stopForeground']);
  });

  test('cancellation and ordinary stop preserve another pending start', () {
    final service = WorkflowService();
    final first = RecordingForeground.start(service);
    final second = RecordingForeground.start(service);
    first.cancel();
    RecordingForeground.stopIfIdle(service);
    expect(service.commands, ['startAsForeground', 'startAsForeground']);
    second.cancel();
    expect(service.commands.last, 'stopForeground');
    expect(service.commands.length, 3);
  });

  test('committed startup retains foreground until its recording ends', () {
    final service = WorkflowService();
    final start = RecordingForeground.start(service);
    RunTracker.runIsActive.value = true;
    RunTracker.activeRunId.value = 'synthetic-tracking';
    start.commit();
    start.cancel();
    RecordingForeground.stopIfIdle(service);
    expect(service.commands, ['startAsForeground']);
    clearSignals();
    RecordingForeground.stopIfIdle(service);
    expect(service.commands, ['startAsForeground', 'stopForeground']);
  });

  for (final owner in ['tracking flag', 'tracking id', 'labeling id']) {
    test('cancellation and ordinary stop preserve $owner', () {
      final service = WorkflowService();
      final start = RecordingForeground.start(service);
      if (owner == 'tracking flag') RunTracker.runIsActive.value = true;
      if (owner == 'tracking id') {
        RunTracker.activeRunId.value = 'synthetic-tracking';
      }
      if (owner == 'labeling id') {
        LabelingController.activeRunId.value = 'synthetic-labeling';
      }
      start.cancel();
      RecordingForeground.stopIfIdle(service);
      expect(service.commands, ['startAsForeground']);
      clearSignals();
      RecordingForeground.stopIfIdle(service);
      expect(service.commands, ['startAsForeground', 'stopForeground']);
    });
  }

  test('pending starts belong to their service instance', () {
    final firstService = WorkflowService();
    final secondService = WorkflowService();
    final first = RecordingForeground.start(firstService);
    final second = RecordingForeground.start(secondService);
    first.cancel();
    expect(firstService.commands, ['startAsForeground', 'stopForeground']);
    expect(secondService.commands, ['startAsForeground']);
    second.cancel();
    expect(secondService.commands, ['startAsForeground', 'stopForeground']);
  });

  test('failed foreground request releases its pending ownership', () {
    final service = _RejectingService();
    expect(() => RecordingForeground.start(service), throwsStateError);
    service.rejectStart = false;
    RecordingForeground.stopIfIdle(service);
    expect(service.commands, ['stopForeground']);
  });
}
