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
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/test_hive_store.dart';
import '../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  Future<Box<Run>> updateAndReopen(Run edit) async {
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final notified = Completer<void>();
    history.addListener(() => notified.complete());

    history.updateRun(edit);
    await notified.future.timeout(const Duration(seconds: 2));
    await Hive.box<Run>('runs').flush();
    await store.reopenRecords();
    return Hive.box<Run>('runs');
  }

  test('only changed metadata requires another upload', () async {
    final history = LabelingHistoryProvider();
    addTearDown(history.dispose);
    final session = labelingFixture()..isSynced = true;
    await history.addRun(session);

    await history.updateRun(session, tags: List.of(session.tags));
    expect(history.completedRuns.single.isSynced, isTrue);

    await history.updateRun(history.completedRuns.single, tags: ['Rain']);
    expect(history.completedRuns.single.isSynced, isFalse);
  });

  test(
    'an edit replaces the first exact ID at its original storage key',
    () async {
      final otherCase = trackingFixture(id: 'Ride', name: 'Different ID');
      final laterMatch = trackingFixture(id: 'ride', name: 'Later match');
      await Hive.box<Run>('runs').putAll({
        7: otherCase,
        18: trackingFixture(id: 'ride', name: 'First match'),
        42: laterMatch,
      });

      final edit = trackingFixture(id: 'ride', name: 'Edited ride');
      final expected = [otherCase.toJson(), edit.toJson(), laterMatch.toJson()];
      final reopened = await updateAndReopen(edit);
      expect(reopened.keys, [7, 18, 42]);
      expect(reopened.values.map((run) => run.toJson()), expected);
    },
  );

  test(
    'an edit with an unknown ID appends one run and retains the original',
    () async {
      final original = trackingFixture(id: 'ride', name: 'Original');
      await Hive.box<Run>('runs').add(original);

      final added = trackingFixture(id: 'another-ride', name: 'New ride');
      final expected = [original.toJson(), added.toJson()];
      final reopened = await updateAndReopen(added);
      expect(reopened.values.map((run) => run.toJson()), expected);
    },
  );
}
