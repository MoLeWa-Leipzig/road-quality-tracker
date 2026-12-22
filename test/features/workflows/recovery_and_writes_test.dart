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

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';

import '../../support/test_hive_store.dart';
import '../../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  test(
    'unfinished persisted run recovers once without losing records',
    () async {
      final run = trackingFixture()..endTime = null;
      final other = trackingFixture(id: 'other-run', name: 'Other ride');
      final otherBefore = other.toJson();
      await Hive.box<Run>('runs').addAll([run, other]);
      final live = await Hive.openBox('runLoggerCurrent');
      final log =
          RunLog(runId: run.id, startTime: fixtureTime)
            ..recentPoints = [
              fixtureTime.add(const Duration(seconds: 1)),
              fixtureTime.add(const Duration(seconds: 2)),
            ]
            ..fullLog = ['Synthetic unfinished run'];
      await live.put('lastRunLog', log);
      await Hive.close();
      await Hive.openBox<Run>('runs');
      await Hive.openBox<Run>('sessions');
      final history = TrackingHistoryProvider();
      addTearDown(history.dispose);
      final recovered = await RunLogger.create(history);
      recovered.dispose();
      final bugs = await Hive.openBox('runLoggerBugReports');
      expect(bugs.length, 1);
      final saved = bugs.values.single as RunLog;
      expect(saved.runId, run.id);
      expect(saved.endTime, fixtureTime.add(const Duration(seconds: 2)));
      expect(
        saved.warnings.where((v) => v.contains('SUDDEN SHUTDOWN')),
        hasLength(1),
      );
      expect(saved.recentPoints, log.recentPoints);
      expect(Hive.box('runLoggerCurrent').get('lastRunLog'), isNull);
      final again = await RunLogger.create(history);
      again.dispose();
      expect(
        bugs.length,
        1,
        reason: 'Reopening recovery must not duplicate the warning log.',
      );
      await store.reopenRecords();
      final records = Hive.box<Run>('runs').values.toList();
      expect(records.map((r) => r.id), unorderedEquals([run.id, other.id]));
      final restored = records.singleWhere((r) => r.id == run.id);
      expect(restored.endTime, fixtureTime.add(const Duration(seconds: 2)));
      expect(
        restored.runPoints.map((p) => p.toJson()).toList(),
        run.runPoints.map((p) => p.toJson()).toList(),
      );
      expect(
        records.singleWhere((r) => r.id == other.id).toJson(),
        otherBefore,
      );
      final reopenedBugs = await Hive.openBox('runLoggerBugReports');
      expect(reopenedBugs.length, 1);
      expect((reopenedBugs.values.single as RunLog).runId, run.id);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );

  test(
    'closely spaced updates retain the final edit after reopen',
    () async {
      final history = TrackingHistoryProvider();
      addTearDown(history.dispose);
      final original = trackingFixture();
      final other = trackingFixture(id: 'other-run', name: 'Other ride');
      final otherBefore = other.toJson();
      history.addRun(original);
      history.addRun(other);
      await Hive.box<Run>('runs').flush();
      final first = original.copy()..name = 'First edit';
      final last =
          original.copy()
            ..name = 'Final edit'
            ..tags = ['Final'];
      final completedWrite = Completer<void>();
      void observe() {
        if (!completedWrite.isCompleted) completedWrite.complete();
      }

      history.addListener(observe);
      history.updateRun(first);
      history.updateRun(last);
      await completedWrite.future.timeout(const Duration(seconds: 2));
      await Hive.box<Run>('runs').flush();
      history.removeListener(observe);
      await store.reopenRecords();
      final records = Hive.box<Run>('runs').values.toList();
      expect(
        records.map((r) => r.id),
        unorderedEquals([original.id, other.id]),
      );
      expect(
        records.singleWhere((r) => r.id == original.id).toJson(),
        last.toJson(),
      );
      expect(
        records.singleWhere((r) => r.id == other.id).toJson(),
        otherBefore,
      );
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );
}
