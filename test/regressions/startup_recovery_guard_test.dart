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
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';

import '../support/test_hive_store.dart';
import '../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  for (final completed in [false, true]) {
    test(
      'startup preserves storage with a ${completed ? "completed" : "missing"} current log',
      () async {
        final run = trackingFixture();
        final expectedRun = run.toJson();
        await Hive.box<Run>('runs').add(run);
        final live = await Hive.openBox('runLoggerCurrent');
        final current =
            completed
                ? (RunLog(runId: run.id, startTime: fixtureTime)
                  ..endTime = run.endTime)
                : null;
        await live.put('lastRunLog', current);
        final expectedCurrent = current?.toString();
        final prior = RunLog(runId: 'prior', startTime: fixtureTime)
          ..warnings = ['Existing warning'];
        final expectedPrior = prior.toString();
        final reports = await Hive.openBox('runLoggerBugReports');
        await reports.add(prior);
        await store.reopenRecords();

        final history = TrackingHistoryProvider();
        addTearDown(history.dispose);
        final logger = await RunLogger.create(history);
        expect(logger.runIsActive, isFalse);
        logger.dispose();

        await store.reopenRecords();
        expect(Hive.box<Run>('runs').values.single.toJson(), expectedRun);
        final reopenedLive = await Hive.openBox('runLoggerCurrent');
        expect(reopenedLive.get('lastRunLog')?.toString(), expectedCurrent);
        final reopenedReports = await Hive.openBox('runLoggerBugReports');
        expect(reopenedReports.values.single.toString(), expectedPrior);
      },
    );
  }
}
