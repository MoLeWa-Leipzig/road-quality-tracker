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

import '../support/labeling_harness.dart';
import '../support/workflow_harness.dart';

void main() {
  for (final leavePage in [false, true]) {
    testWidgets(
      'labeling settings confirm ${leavePage ? "after removal" : "while mounted"}',
      (tester) async {
        final h = LabelingHarness();
        await h.open(tester);
        await h.openSettings(tester);
        await tester.enterText(find.byType(TextField).first, '500');
        if (leavePage) await h.removePage(tester);
        await h.confirmSettings(tester);

        expect(tester.takeException(), isNull);
        expect(h.controller.offset.inMilliseconds, leavePage ? 350 : 500);
        expect(h.controller.sessionActive.value, !leavePage);
        expect(h.service.starts, leavePage ? 0 : 1);
        expect(Hive.box<Run>('sessions').length, leavePage ? 0 : 1);
        if (h.controller.runIsActive) {
          await pumpIo(tester, () async {
            await h.controller.endRun();
            await Hive.box<Run>('sessions').flush();
          });
        }
      },
    );

    testWidgets(
      'labeling tag save ${leavePage ? "after removal" : "while mounted"}',
      (tester) async {
        final h = LabelingHarness();
        await h.open(tester);
        await h.openSettings(tester);
        await h.confirmSettings(tester);
        final id = h.controller.activeRun!.id;
        await tester.tap(find.text('End session'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Save session'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'synthetic tag');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        if (leavePage) await h.removePage(tester);
        await tester.tap(find.text('Save session'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(h.controller.sessionActive.value, isFalse);
        expect(h.service.starts, 1);
        expect(h.service.stops, 1);

        await tester.pumpWidget(const SizedBox.shrink());
        await pumpIo(tester, () async {
          await Hive.box<Run>('sessions').flush();
          await h.store.reopenRecords();
        });
        final run = Hive.box<Run>('sessions').values.single;
        expect(run.id, id);
        expect(run.endTime, isNotNull);
        expect(run.tags, leavePage ? isEmpty : ['Synthetic Tag']);
      },
    );
  }
}
