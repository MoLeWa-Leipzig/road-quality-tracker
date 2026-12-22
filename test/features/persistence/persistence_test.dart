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

import '../../support/test_hive_store.dart';
import '../../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  test(
    'both record types retain complete usable values after disk reopen',
    () async {
      final tracking = TrackingHistoryProvider();
      final labeling = LabelingHistoryProvider();
      final ride = trackingFixture()..isSynced = true;
      tracking.addRun(ride);
      labeling.addRun(labelingFixture());
      await Hive.box<Run>('runs').flush();
      await Hive.box<Run>('sessions').flush();
      tracking.dispose();
      labeling.dispose();
      await store.reopenRecords();
      expect(
        normalizeWireDates(Hive.box<Run>('runs').values.single.toJson()),
        expectedTrackingJson(),
      );
      expect(Hive.box<Run>('runs').values.single.isSynced, isTrue);
      expect(
        normalizeWireDates(Hive.box<Run>('sessions').values.single.toJson()),
        expectedLabelingJson(),
      );
      expect(Hive.box<Run>('sessions').values.single.isSynced, isFalse);
    },
  );

  test('update by ID retains the other record after reopen', () async {
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final first = trackingFixture();
    final second = trackingFixture(id: 'tracking-b', name: 'Other ride');
    history.addRun(first);
    history.addRun(second);
    await Hive.box<Run>('runs').flush();
    final notified = Completer<void>();
    void listener() {
      if (!notified.isCompleted) notified.complete();
    }

    history.addListener(listener);
    final updated = first.copy()..name = 'Edited ride';
    updated.tags.add('Updated');
    history.updateRun(updated);
    await notified.future.timeout(const Duration(seconds: 2));
    history.removeListener(listener);
    await store.reopenRecords();
    final records = Hive.box<Run>('runs').values.toList();
    expect(records.length, 2);
    expect(records.first.id, first.id);
    expect(records.first.name, 'Edited ride');
    expect(records.first.tags, ['Synthetic', 'Smooth', 'Updated']);
    expect(
      normalizeWireDates(records.last.toJson()),
      expectedTrackingJson(id: 'tracking-b', name: 'Other ride'),
    );
  });

  test('deleting one record retains the other after reopen', () async {
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    history.addRun(trackingFixture());
    history.addRun(trackingFixture(id: 'tracking-b', name: 'Other ride'));
    await Hive.box<Run>('runs').flush();
    history.deleteRun(0);
    await Hive.box<Run>('runs').flush();
    await store.reopenRecords();
    expect(
      normalizeWireDates(Hive.box<Run>('runs').values.single.toJson()),
      expectedTrackingJson(id: 'tracking-b', name: 'Other ride'),
    );
  });
}
