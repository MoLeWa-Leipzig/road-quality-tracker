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
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';

import '../../support/test_hive_store.dart';
import '../../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  late TrackingHistoryProvider history;
  late RunLogger logger;

  setUp(() async {
    await store.open();
    history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    logger = await RunLogger.create(history);
    addTearDown(logger.dispose);
  });
  tearDown(store.close);

  test('report preserves levels and counts for repeated messages', () async {
    await logger.saveInitialRunLog('synthetic-repeated-events');

    logger.logEvent('Sampling started');
    logger.logEvent('Sampling started');
    logger.logWarning('GPS unavailable');
    logger.logWarning('GPS unavailable');
    await logger.endRun();

    final reports = await Hive.openBox('runLoggerBugReports');
    final report = reports.values.single as RunLog;
    final event = report.fullLog.singleWhere(
      (line) => line.contains('Sampling started'),
    );
    final warning = report.fullLog.singleWhere(
      (line) => line.contains('GPS unavailable'),
    );
    expect(event, allOf(contains('[INFO]'), contains('[2x]')));
    expect(warning, contains('[WARN]'));
    expect(
      report.warnings.single,
      allOf(contains('GPS unavailable'), contains('[2x]')),
    );
  });

  for (final lowDensity in [false, true]) {
    final kind = lowDensity ? 'warning' : 'normal';
    test('a $kind report persists without closing shared storage', () async {
      final liveBox = Hive.box('runLoggerCurrent');
      final run = trackingFixture();
      if (lowDensity) {
        run.endTime = run.startTime.add(const Duration(seconds: 30));
      }
      await history.addRun(run);
      await logger.startRunLog(run.id);
      await logger.checkPointDensity(run);
      await logger.endRun();

      expect(liveBox.get('lastRunLog'), isNull);
      expect(history.getRunById(run.id), isNotNull);

      await Hive.close();
      final box = await Hive.openBox(
        lowDensity ? 'runLoggerBugReports' : 'runLoggerCurrent',
      );
      final report =
          (lowDensity ? box.values.single : box.get('lastNormalRunLog'))
              as RunLog;
      expect(report.runId, run.id);
      expect(report.endTime, isNotNull);
      expect(report.warnings.isNotEmpty, lowDensity);
    });
  }
}
