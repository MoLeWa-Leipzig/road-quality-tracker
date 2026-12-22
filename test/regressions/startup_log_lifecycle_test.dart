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
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/pages/tracking_page.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

class ObservedHistory extends TrackingHistoryProvider {
  int recentReads = 0;

  @override
  Run? getMostRecentRun() {
    recentReads++;
    return super.getMostRecentRun();
  }
}

class DelayedStartupLogger extends QuietLogger {
  final RunLogger owner;
  final result = Completer<RunLog?>();
  bool requested = false;
  bool popupShown = false;

  DelayedStartupLogger(this.owner);

  @override
  bool get hasShownBugPopup => popupShown;

  @override
  void markBugPopupShown() => popupShown = true;

  @override
  Future<RunLog?> getMostRecentUnreviewedLog() {
    requested = true;
    return result.future;
  }

  @override
  Future<void> runDiagnosticCheck(Future<void> Function() check) =>
      owner.runDiagnosticCheck(check);

  @override
  void dispose() => owner.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  for (final leavePage in [true, false]) {
    timedWidgetTest(
      leavePage
          ? 'Disposed tracking page ignores a delayed startup log result'
          : 'Mounted tracking page still shows a delayed matching warning',
      (tester) async {
        await configureView(tester);
        final inputs = WorkflowInputs()..install();
        final history = ObservedHistory();
        late RunLogger owner;
        await tester.runAsync(() async {
          history.addRun(trackingFixture());
          await Hive.box<Run>('runs').flush();
          owner = await RunLogger.create(history);
        });
        final logger = DelayedStartupLogger(owner);
        final tracker = RunTracker.create(logger);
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
          expect(logger.requested, isTrue);
          expect(history.recentReads, 0);
          if (leavePage) await tester.pumpWidget(const SizedBox.shrink());

          logger.result.complete(
            leavePage
                ? null
                : (RunLog(runId: trackingFixture().id, startTime: fixtureTime)
                  ..warnings = ['Synthetic delayed warning']),
          );
          await tester.pump();
          await pumpIo(tester, owner.waitForDiagnosticChecks);
          expect(history.recentReads, leavePage ? 0 : 1);
          expect(logger.popupShown, !leavePage);
          expect(
            find.text('Warning detected'),
            leavePage ? findsNothing : findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          if (!logger.result.isCompleted) logger.result.complete(null);
          await pumpIo(tester, owner.waitForDiagnosticChecks);
          tracker.dispose();
          history.dispose();
        }
      },
    );
  }

  for (final reopen in [false, true]) {
    test(
      'Storage ${reopen ? "reopen" : "shutdown"} waits for every late startup open',
      () async {
        final history = TrackingHistoryProvider();
        final logger = await RunLogger.create(history);
        store.beforeStorageClose = logger.waitForDiagnosticChecks;
        final first = Completer<void>();
        final second = Completer<void>();
        final opened = <String>[];
        var closed = false;
        final checks = [
          logger.runDiagnosticCheck(() async {
            await first.future;
            await Hive.openBox('runLoggerBugReports');
            opened.add('bugs');
          }),
          logger.runDiagnosticCheck(() async {
            await second.future;
            await Hive.openBox('startupDiagnostic');
            opened.add('diagnostic');
          }),
        ];
        final closing = (reopen ? store.reopenRecords() : store.close()).then((
          _,
        ) {
          closed = true;
          storeClosed = !reopen;
        });
        try {
          await Future<void>.value();
          expect(closed, isFalse);
          first.complete();
          await checks.first;
          expect(Hive.isBoxOpen('runLoggerBugReports'), isTrue);
          expect(closed, isFalse, reason: 'The second startup open is held.');
          second.complete();
          await closing;
          await Future.wait(checks);
          expect(opened, ['bugs', 'diagnostic']);
          expect(Hive.isBoxOpen('runLoggerBugReports'), isFalse);
          expect(Hive.isBoxOpen('startupDiagnostic'), isFalse);
          expect(Hive.isBoxOpen('runs'), reopen);
          expect(Hive.isBoxOpen('sessions'), reopen);
          expect(await store.directory.exists(), reopen);
        } finally {
          if (!first.isCompleted) first.complete();
          if (!second.isCompleted) second.complete();
          await Future.wait(checks);
          await closing;
          logger.dispose();
          history.dispose();
          store.beforeStorageClose = null;
        }
      },
    );
  }

  test(
    'Startup drain propagates failures and releases completed work',
    () async {
      final history = TrackingHistoryProvider();
      final logger = await RunLogger.create(history);
      final release = Completer<void>();
      final failure = StateError('Synthetic startup failure');
      final check = logger.runDiagnosticCheck(() async {
        await release.future;
        throw failure;
      });
      final checkResult = expectLater(check, throwsA(same(failure)));
      final drainResult = expectLater(
        logger.waitForDiagnosticChecks(),
        throwsA(same(failure)),
      );
      try {
        release.complete();
        await Future.wait([checkResult, drainResult]);
        await logger.waitForDiagnosticChecks();
      } finally {
        logger.dispose();
        history.dispose();
      }
    },
  );
}
