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
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/config/log_storage_keys.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/pages/tracking_page.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

class _HeldLogger extends QuietLogger {
  final RunLogger owner;
  final release = Completer<void>();
  bool holdChecks = false;
  int heldChecks = 0;

  _HeldLogger(this.owner);

  @override
  bool get hasShownBugPopup => false;

  @override
  Future<RunLog?> getMostRecentUnreviewedLog() async => null;

  @override
  Future<void> runDiagnosticCheck(Future<void> Function() check) {
    if (!holdChecks) return owner.runDiagnosticCheck(check);
    heldChecks++;
    return owner.runDiagnosticCheck(() async {
      await release.future;
      await check();
    });
  }

  @override
  void dispose() => owner.dispose();
}

void main() {
  final store = TestHiveStore();
  var storeClosed = false;
  setUp(() async {
    storeClosed = false;
    store.beforeStorageClose = null;
    await store.open();
  });
  tearDown(() async {
    if (!storeClosed) await store.close();
  });

  for (final mode in ['shutdown', 'reopen', 'warning']) {
    final reopen = mode != 'shutdown';
    final showWarning = mode == 'warning';
    timedWidgetTest(
      showWarning
          ? 'mounted post-save diagnostic preserves warning and badge'
          : 'post-save diagnostic delays storage $mode',
      (tester) async {
        await configureView(tester);
        final inputs = WorkflowInputs()..install();
        final history = TrackingHistoryProvider();
        late RunLogger owner;
        await tester.runAsync(() async {
          owner = await RunLogger.create(history);
        });
        final logger = _HeldLogger(owner);
        final tracker = RunTracker.create(logger);
        store.beforeStorageClose = owner.waitForDiagnosticChecks;
        Future<void>? checking;
        Future<void>? closing;
        try {
          await tester.pumpWidget(
            testApp(
              ChangeNotifierProvider<TrackingHistoryProvider>.value(
                value: history,
                child: TrackingPage(
                  runTracker: tracker,
                  backgroundService: WorkflowService(),
                  logger: logger,
                ),
              ),
            ),
          );
          await inputs.sample(tester);
          await tester.pump(const Duration(milliseconds: 150));
          await pumpIo(tester, owner.waitForDiagnosticChecks);

          final run = trackingFixture();
          if (showWarning) {
            await pumpIo(tester, () async {
              final box = await Hive.openBox(LogStorageKeys.bugReportsBox);
              await box.add(
                RunLog(runId: run.id, startTime: fixtureTime)
                  ..warnings = ['Synthetic post-save warning'],
              );
            });
          }
          logger.holdChecks = true;
          final page = find.byType(TrackingPage);
          final dynamic state = tester.state(page);
          checking =
              state.checkLastRunForBugs(tester.element(page), run)
                  as Future<void>;
          expect(logger.heldChecks, 1);
          if (showWarning) {
            logger.release.complete();
            await pumpIo(tester, () => checking!);
            await tester.pumpAndSettle();
            expect(find.text('Warning detected'), findsOneWidget);
            expect(hasUnreviewedLogsNotifier.value, isTrue);
          }
          await tester.pumpWidget(const SizedBox.shrink());

          var finished = false;
          await tester.runAsync(() async {
            closing = (reopen ? store.reopenRecords() : store.close()).then((
              _,
            ) {
              finished = true;
              storeClosed = !reopen;
            });
          });
          await tester.pump();
          if (!showWarning) {
            expect(finished, isFalse);
            logger.release.complete();
          }
          await pumpIo(tester, () => Future.wait([checking!, closing!]));

          expect(finished, isTrue);
          expect(Hive.isBoxOpen('runLoggerBugReports'), isFalse);
          expect(Hive.isBoxOpen('runs'), reopen);
          expect(Hive.isBoxOpen('sessions'), reopen);
          expect(await tester.runAsync(store.directory.exists), reopen);
          expect(find.text('Warning detected'), findsNothing);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          if (!logger.release.isCompleted) logger.release.complete();
          await pumpIo(tester, () async {
            await checking;
            await owner.waitForDiagnosticChecks();
            await closing;
          });
          tracker.dispose();
          history.dispose();
          hasUnreviewedLogsNotifier.value = false;
          store.beforeStorageClose = null;
        }
      },
    );
  }
}
