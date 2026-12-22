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
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/config/log_storage_keys.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  for (final action in ['review', 'delete', 'clear']) {
    for (final leavePage in [false, true]) {
      testWidgets(
        'run log $action completes (page removed: $leavePage)',
        (tester) async {
          await configureView(tester);
          final history = TrackingHistoryProvider();
          addTearDown(history.dispose);
          addTearDown(() => hasUnreviewedLogsNotifier.value = false);
          final report = RunLog(
            runId: 'synthetic-report',
            startTime: fixtureTime,
          )..warnings = ['Synthetic warning'];
          final box = await pumpIo(tester, () async {
            final reports = await Hive.openBox(LogStorageKeys.bugReportsBox);
            await Hive.openBox(LogStorageKeys.currentBox);
            await reports.add(report);
            await updateUnreviewedLogState();
            return reports;
          });
          try {
            await tester.pumpWidget(
              testApp(
                ChangeNotifierProvider.value(
                  value: history,
                  child: const LogPage(),
                ),
              ),
            );
            await tester.pump();

            if (action == 'clear') {
              await tester.tap(find.text('Clear all logs'));
            } else {
              await tester.tap(find.text(report.runId));
            }
            await tester.pumpAndSettle();
            if (action == 'delete') {
              await tester.tap(find.text('Delete'));
              await tester.pumpAndSettle();
            }

            await tester.tap(
              find.text(action == 'review' ? 'Close' : 'Delete'),
            );
            await tester.pump();
            expect(hasUnreviewedLogsNotifier.value, isTrue);
            if (leavePage) await tester.pumpWidget(const SizedBox.shrink());
            await pumpIo(tester, box.flush);

            expect(tester.takeException(), isNull);
            expect(hasUnreviewedLogsNotifier.value, isFalse);
            if (action == 'review') {
              expect((box.values.single as RunLog).reviewed, isTrue);
            } else {
              expect(box.isEmpty, isTrue);
              if (!leavePage) {
                expect(find.text('No logs found.'), findsOneWidget);
              }
            }
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            await pumpIo(tester, box.close);
          }
        },
        timeout: const Timeout(Duration(seconds: 10)),
      );
    }
  }

  for (final normalLog in [false, true]) {
    testWidgets(
      'log details close after their page is removed (normal log: $normalLog)',
      (tester) async {
        await configureView(tester);
        final history = TrackingHistoryProvider();
        final visible = ValueNotifier(true);
        addTearDown(history.dispose);
        addTearDown(visible.dispose);
        addTearDown(() => hasUnreviewedLogsNotifier.value = false);
        final report = RunLog(
          runId: 'synthetic-dialog-report',
          startTime: fixtureTime,
        );
        final reports = await pumpIo(tester, () async {
          final box = await Hive.openBox(LogStorageKeys.bugReportsBox);
          final live = await Hive.openBox(LogStorageKeys.currentBox);
          if (normalLog) {
            await live.put(LogStorageKeys.lastNormalRun, report);
          } else {
            report.warnings = ['Synthetic warning'];
            await box.add(report);
          }
          await updateUnreviewedLogState();
          return box;
        });

        try {
          await tester.pumpWidget(
            testApp(
              ChangeNotifierProvider.value(
                value: history,
                child: ValueListenableBuilder<bool>(
                  valueListenable: visible,
                  builder:
                      (_, shown, __) =>
                          shown
                              ? const LogPage()
                              : const Scaffold(body: Text('Replacement page')),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.tap(
            find.text(normalLog ? 'No warning(s)' : report.runId),
          );
          await tester.pumpAndSettle();
          visible.value = false;
          await tester.pump();
          expect(find.byType(LogPage), findsNothing);
          expect(find.byType(AlertDialog), findsOneWidget);

          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          await pumpIo(tester, reports.flush);

          expect(find.byType(AlertDialog), findsNothing);
          expect(find.text('Replacement page'), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (!normalLog) {
            expect((reports.values.single as RunLog).reviewed, isTrue);
            expect(hasUnreviewedLogsNotifier.value, isFalse);
          }
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await pumpIo(tester, reports.flush);
        }
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );
  }
}
