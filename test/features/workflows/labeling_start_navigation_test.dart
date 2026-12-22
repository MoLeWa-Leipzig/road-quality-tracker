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
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/models/run.dart';
import '../../support/workflow_harness.dart';

void main() {
  timedWidgetTest(
    'leaving labeling during startup creates no abandoned session',
    (tester) async {
      final h = WorkflowHarness();
      await h.open(tester);
      await h.startLabeling(tester, finishDelay: false);
      await h.tab(tester, 'History');
      await tester.pump(const Duration(milliseconds: 400));
      await pumpIo(tester, () => Hive.box<Run>('sessions').flush());
      expect(h.controller.sessionActive.value, isFalse);
      expect(Hive.box<Run>('sessions').values, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
