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
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/widgets/history_edit_dialog.dart';

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

void main() {
  testWidgets(
    'history editor keeps the draft through a failed write and retry',
    (tester) async {
      await configureView(tester);
      late BuildContext host;
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                host = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final firstWrite = Completer<void>();
      final retryWrite = Completer<void>();
      final attempts = <HistoryEditResult>[];
      showDialog<void>(
        context: host,
        barrierDismissible: false,
        builder:
            (context) => HistoryEditDialog(
              runTypeSingular: 'Run',
              isTracking: true,
              initialName: 'Original ride',
              initialVehicle: 'Bike',
              initialTags: const [],
              onCancel: () => Navigator.of(context).pop(),
              onSave: (edit) {
                attempts.add(edit);
                return attempts.length == 1
                    ? firstWrite.future
                    : retryWrite.future;
              },
            ),
      );
      await tester.pumpAndSettle();
      final name = find.widgetWithText(TextField, 'Run name');
      final save = find.text('Save');
      await tester.enterText(name, 'Renamed ride');
      await tester.enterText(
        find.widgetWithText(TextField, 'Add tag'),
        'riverside',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text('Saving…'), findsOneWidget);
      expect(tester.widget<TextField>(name).enabled, isFalse);
      expect(attempts, hasLength(1));
      await Navigator.of(tester.element(find.byType(AlertDialog))).maybePop();
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);

      firstWrite.completeError(StateError('Synthetic write failed'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save changes. Please try again.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(name).controller!.text, 'Renamed ride');
      expect(find.text('Riverside'), findsOneWidget);

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(attempts.map((edit) => edit.name), [
        'Renamed ride',
        'Renamed ride',
      ]);
      expect(attempts.map((edit) => edit.tags), [
        ['Riverside'],
        ['Riverside'],
      ]);
      retryWrite.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final action in ['Save', 'Cancel', 'Close', 'remove page']) {
    final tracking = action == 'Save' || action == 'Cancel';
    testWidgets('history editor releases controllers after $action', (
      tester,
    ) async {
      final h = WorkflowHarness();
      await h.open(tester);
      final run = tracking ? trackingFixture() : labelingFixture();
      if (tracking) run.vehicleType = 'Synthetic Cart';
      final expected = run.toJson();
      await pumpIo(tester, () async {
        (tracking ? h.tracking : h.labeling).addRun(run);
        await Hive.box<Run>(tracking ? 'runs' : 'sessions').flush();
      });
      await h.tab(tester, 'History');
      if (!tracking) {
        await tester.tap(find.text('Labeling sessions'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip(tracking ? 'Edit run' : 'Edit session'));
      await tester.pumpAndSettle();
      final controllers =
          tester
              .widgetList<TextField>(find.byType(TextField))
              .map((field) => field.controller!)
              .toList();
      expect(controllers.length, tracking ? 3 : 2);
      await tester.enterText(
        find.widgetWithText(TextField, tracking ? 'Run name' : 'Session name'),
        '   ',
      );
      if (tracking) {
        await tester.enterText(
          find.widgetWithText(TextField, 'Your vehicle'),
          ' cargo bike ',
        );
      }
      await tester.enterText(
        find.widgetWithText(TextField, 'Add tag'),
        'dusty',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      void probe() {}
      if (action == 'remove page') {
        await tester.pumpWidget(const SizedBox.shrink());
      } else {
        if (action == 'Close') {
          await tester.tap(find.byTooltip('Close'));
        } else {
          await tester.tap(find.text(action));
        }
        await tester.pump();
        // Route completion precedes the exit animation; fields still own the
        // controllers until the dialog actually unmounts.
        for (final controller in controllers) {
          controller.addListener(probe);
          controller.removeListener(probe);
        }
        if (action == 'Save') {
          await pumpIo(tester, () => Hive.box<Run>('runs').flush());
        }
        await tester.pumpAndSettle();
      }
      for (final controller in controllers) {
        expect(() => controller.addListener(probe), throwsFlutterError);
      }
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await pumpIo(tester, () async {
        await Hive.box<Run>(tracking ? 'runs' : 'sessions').flush();
        await h.store.reopenRecords();
      });
      if (action == 'Save') {
        expected['vehicleType'] = 'Cargo Bike';
        expected['tags'] = ['Synthetic', 'Smooth', 'Dusty'];
      }
      final restored =
          Hive.box<Run>(tracking ? 'runs' : 'sessions').values.single;
      expect(restored.toJson(), expected);
    });
  }
}
