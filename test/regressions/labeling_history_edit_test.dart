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

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

void main() {
  testWidgets('session editor scrolls through tags on a compact screen', (
    tester,
  ) async {
    final h = WorkflowHarness();
    await h.open(tester);
    tester.view.physicalSize = const Size(320, 568);
    final session =
        labelingFixture()
          ..tags = List.generate(24, (index) => 'Road section ${index + 1}');
    await pumpIo(tester, () async {
      h.labeling.addRun(session);
      await Hive.box<Run>('sessions').flush();
    });
    await h.tab(tester, 'History');
    await tester.tap(find.text('Labeling sessions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit session'));
    await tester.pumpAndSettle();
    expect(find.text('Edit session information'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final name = find.widgetWithText(TextField, 'Session name');
    await tester.enterText(name, 'Renamed session');
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final lastTag = find.text('Road section 24');
    await tester.ensureVisible(lastTag);
    await tester.pumpAndSettle();
    expect(lastTag.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Save').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Save'));
    tester.view.resetViewInsets();
    await pumpIo(tester, () => Hive.box<Run>('sessions').flush());
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Renamed session'), findsOneWidget);
  });

  for (final save in [false, true]) {
    testWidgets(
      'labeling history edit ${save ? "saves" : "cancels"} without adding a vehicle',
      (tester) async {
        final h = WorkflowHarness();
        await h.open(tester);
        final session = labelingFixture();
        final expected = session.toJson();
        await pumpIo(tester, () async {
          h.labeling.addRun(session);
          await Hive.box<Run>('sessions').flush();
        });
        await h.tab(tester, 'History');
        await tester.tap(find.text('Labeling sessions'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit session'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Vehicle type'), findsNothing);
        await tester.enterText(
          find.widgetWithText(TextField, 'Session name'),
          'Edited session',
        );
        final tagField = find.widgetWithText(TextField, 'Add tag');
        await tester.enterText(tagField, 'wet');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.tap(find.text(save ? 'Save' : 'Cancel'));
        if (save) {
          await pumpIo(tester, () => Hive.box<Run>('sessions').flush());
        }
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpIo(tester, () async {
          await Hive.box<Run>('sessions').flush();
          await h.store.reopenRecords();
        });
        if (save) {
          expected['name'] = 'Edited session';
          expected['tags'] = ['Synthetic', 'Wet'];
        }
        final restored = Hive.box<Run>('sessions').values.single;
        expect(restored.toJson(), expected);
        expect(restored.vehicleType, isNull);
      },
    );
  }
}
