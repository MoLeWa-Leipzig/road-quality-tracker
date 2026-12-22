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
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/test_hive_store.dart';
import '../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  test('ID lookup returns the first exact match in stored order', () async {
    await Hive.box<Run>('runs').addAll([
      trackingFixture(id: 'Ride', name: 'Capitalized ID'),
      trackingFixture(id: 'ride', name: 'First match'),
      trackingFixture(id: 'ride', name: 'Later match'),
    ]);
    await store.reopenRecords();
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);

    expect(history.getRunById('ride')?.name, 'First match');
    expect(history.getRunById('Ride')?.name, 'Capitalized ID');
    expect(history.getRunById('missing'), isNull);
  });

  test(
    'latest lookup returns the last stored run tied for newest start',
    () async {
      final history = TrackingHistoryProvider();
      addTearDown(history.dispose);
      expect(history.getMostRecentRun(), isNull);

      Run ride(String name, int day) => Run(
        id: name,
        name: name,
        startTime: DateTime.utc(2026, 1, day),
        isSynced: false,
        vehicleType: 'Bike',
      );
      await Hive.box<Run>('runs').addAll([
        ride('Oldest', 1),
        ride('First at latest time', 3),
        ride('Second at latest time', 3),
        ride('Last stored', 2),
      ]);

      expect(history.getMostRecentRun()?.id, 'Second at latest time');
    },
  );

  test(
    'closed history returns null by ID and reports a storage error for latest',
    () async {
      final history = TrackingHistoryProvider();
      addTearDown(history.dispose);
      await Hive.box<Run>('runs').close();

      expect(history.getRunById('missing'), isNull);
      expect(history.getMostRecentRun, throwsA(isA<HiveError>()));
    },
  );
}
