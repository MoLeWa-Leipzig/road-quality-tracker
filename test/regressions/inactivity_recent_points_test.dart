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

import '../support/test_hive_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  test('inactivity records the last 15 point times in arrival order', () async {
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final logger = await RunLogger.create(history);
    addTearDown(logger.dispose);
    await logger.saveInitialRunLog('synthetic-inactivity');

    final start = DateTime(2000, 1, 2, 0, 4);
    final points = List.generate(16, (i) => start.add(Duration(seconds: i)));
    for (final point in points) {
      logger.logPoint(point);
    }

    final liveBox = Hive.box('runLoggerCurrent');
    final saved = liveBox.watch(key: 'lastHeartbeat').first;
    logger.checkForInactivity();
    await saved.timeout(const Duration(seconds: 2));
    await liveBox.flush();
    await liveBox.close();

    final reopened = await Hive.openBox('runLoggerCurrent');
    final report = reopened.get('lastRunLog') as RunLog;
    expect(report.recentPoints, points.skip(1).toList());
    expect(report.fullLog.last, contains('[RECENT POINTS]'));
    expect(report.warnings.single, contains('[NO POINTS RECORDED]'));
  });
}
