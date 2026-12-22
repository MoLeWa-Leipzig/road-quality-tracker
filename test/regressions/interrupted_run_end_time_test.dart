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

  Future<void> verifyRecovery({
    required Run run,
    required List<DateTime> logPoints,
    required DateTime expectedRunEnd,
    required DateTime expectedReportEnd,
  }) async {
    await Hive.box<Run>('runs').add(run);
    final liveBox = await Hive.openBox('runLoggerCurrent');
    await liveBox.put(
      'lastRunLog',
      RunLog(runId: run.id, startTime: fixtureTime)..recentPoints = logPoints,
    );

    await store.reopenRecords();
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final logger = await RunLogger.create(history);
    logger.dispose();

    await store.reopenRecords();
    final recovered = Hive.box<Run>('runs').values.single;
    final reports = await Hive.openBox('runLoggerBugReports');
    final report = reports.values.single as RunLog;
    expect(recovered.id, run.id);
    expect(recovered.endTime, expectedRunEnd);
    expect(report.runId, run.id);
    expect(report.endTime, expectedReportEnd);
    expect(report.recentPoints, logPoints);
    final reopenedLiveBox = await Hive.openBox('runLoggerCurrent');
    expect(reopenedLiveBox.get('lastRunLog'), isNull);
  }

  test('an older report cannot shorten a saved run', () {
    final run = trackingFixture();
    final logged = run.runPoints.first.timestamp;
    return verifyRecovery(
      run: run,
      logPoints: [logged],
      expectedRunEnd: run.runPoints.last.timestamp,
      expectedReportEnd: logged,
    );
  });

  test('a newer report cannot extend a saved run', () {
    final run = trackingFixture()..endTime = null;
    final logged = fixtureTime.add(const Duration(seconds: 5));
    return verifyRecovery(
      run: run,
      logPoints: [logged],
      expectedRunEnd: run.runPoints.last.timestamp,
      expectedReportEnd: logged,
    );
  });

  test('an empty run uses the last log entry in recording order', () {
    final later = fixtureTime.add(const Duration(seconds: 9));
    final last = fixtureTime.add(const Duration(seconds: 5));
    return verifyRecovery(
      run: Run.createTracking(fixtureTime, 'Car'),
      logPoints: [later, last],
      expectedRunEnd: last,
      expectedReportEnd: last,
    );
  });

  test('recovery falls back to the log start if neither has points', () {
    return verifyRecovery(
      run: Run.createTracking(
        fixtureTime.subtract(const Duration(seconds: 1)),
        'Car',
      ),
      logPoints: [],
      expectedRunEnd: fixtureTime,
      expectedReportEnd: fixtureTime,
    );
  });
}
