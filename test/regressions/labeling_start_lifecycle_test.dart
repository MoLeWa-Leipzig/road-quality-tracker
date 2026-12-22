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
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/labeling_harness.dart';
import '../support/workflow_harness.dart';

void main() {
  for (final scenario in [
    'mounted',
    'cancelled',
    'tracking already active',
    'tracking becomes active',
    'labeling becomes active',
  ]) {
    testWidgets('labeling delayed start: $scenario', (tester) async {
      final h = LabelingHarness();
      await h.open(tester);
      try {
        if (scenario == 'tracking already active') {
          RunTracker.runIsActive.value = true;
        }
        await h.openSettings(tester);
        await h.confirmSettings(tester, finishDelay: false);
        expect(h.service.starts, 1);
        expect(h.controller.runIsActive, isFalse);
        await tester.pump(const Duration(milliseconds: 100));
        if (scenario == 'tracking becomes active') {
          RunTracker.runIsActive.value = true;
        }
        if (scenario == 'labeling becomes active') {
          h.controller.sessionActive.value = true;
          LabelingController.activeRunId.value = 'other-labeling-session';
        }
        if (scenario != 'mounted') {
          h.visible.value = false;
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 199));
        expect(h.service.stops, 0);
        expect(Hive.box<Run>('sessions').length, 0);
        await tester.pump(const Duration(milliseconds: 1));
        await pumpIo(tester, () => Hive.box<Run>('sessions').flush());
        expect(h.service.stops, scenario == 'cancelled' ? 1 : 0);
        expect(h.controller.runIsActive, scenario == 'mounted');
        expect(Hive.box<Run>('sessions').length, scenario == 'mounted' ? 1 : 0);
        expect(tester.takeException(), isNull);
      } finally {
        RunTracker.runIsActive.value = false;
        if (h.controller.runIsActive) {
          await pumpIo(tester, () async {
            await h.controller.endRun();
            await Hive.box<Run>('sessions').flush();
          });
        }
        LabelingController.activeRunId.value = null;
      }
    });
  }
}
