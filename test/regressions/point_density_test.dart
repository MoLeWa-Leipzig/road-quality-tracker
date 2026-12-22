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
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/test_hive_store.dart';
import '../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  Future<RunLog> checkDensity(Duration elapsed) async {
    final originalInterval = RunTracker.samplingIntervalMs;
    addTearDown(() => RunTracker.samplingIntervalMs = originalInterval);
    // With two points, the 20% tolerance allows 2 × 8500 × 1.2 = 20400 ms.
    RunTracker.samplingIntervalMs = 8500;
    final run = trackingFixture();
    run.endTime = run.startTime.add(elapsed);

    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final logger = await RunLogger.create(history);
    addTearDown(logger.dispose);
    await logger.saveInitialRunLog(run.id);
    await logger.checkPointDensity(run);

    await Hive.box('runLoggerCurrent').close();
    final reopened = await Hive.openBox('runLoggerCurrent');
    return reopened.get('lastRunLog') as RunLog;
  }

  test('a run lasting exactly 20 seconds has no point-density entry', () async {
    final log = await checkDensity(const Duration(seconds: 20));
    expect(log.fullLog, isNot(anyElement(contains('POINT COUNT'))));
    expect(log.warnings, isEmpty);
  });

  test('an interval exactly 20% over target is accepted', () async {
    final log = await checkDensity(const Duration(milliseconds: 20400));
    expect(log.fullLog.last, contains('[POINT COUNT]'));
    expect(log.warnings, isEmpty);
  });

  test('one millisecond per point above the limit records a warning', () async {
    final log = await checkDensity(const Duration(milliseconds: 20402));
    expect(log.warnings.single, contains('[LOW POINT COUNT]'));
    expect(log.fullLog.last, contains('[LOW POINT COUNT]'));
  });
}
