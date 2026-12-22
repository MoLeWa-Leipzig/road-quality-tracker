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

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/config/history_config.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_point.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/utils/time_utils.dart';

import '../../support/test_hive_store.dart';
import '../../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  test('tracking wire contract preserves complete values and ordering', () {
    final history = HistoryProvider(config: HistoryConfig.tracking);
    addTearDown(history.dispose);
    expect(
      normalizeWireDates(jsonDecode(history.buildJson([trackingFixture()]))),
      {
        'runs': [expectedTrackingJson()],
      },
    );
  });

  test('labeling wire contract preserves events, labels and potholes', () {
    final history = HistoryProvider(config: HistoryConfig.labeling);
    addTearDown(history.dispose);
    expect(
      normalizeWireDates(jsonDecode(history.buildJson([labelingFixture()]))),
      {
        'sessions': [expectedLabelingJson()],
      },
    );
    final unfinished = trackingFixture()..endTime = null;
    expect(unfinished.toJson()['endTime'], '');
  });

  test('copying and editing records does not mutate original data', () {
    for (final original in [trackingFixture(), labelingFixture()]) {
      final before = jsonEncode(original.toJson());
      final copy = original.copy();
      expect(copy.toJson(), original.toJson());
      copy.tags.add('New');
      copy.name = 'Edited';
      copy.runPoints.clear();
      copy.labeledPoints.clear();
      copy.labelEvents.clear();
      expect(jsonEncode(original.toJson()), before);
    }
  });

  test('D02 UTC export is parseable and preserves the exact instant', () {
    final instant = DateTime.utc(2026, 1, 15, 12, 0, 0, 123, 456);
    expect(toIsoWithOffset(instant), '2026-01-15T12:00:00.123456+00:00');
    expect(
      DateTime.tryParse(toIsoWithOffset(instant)),
      instant,
      reason: 'An exported timestamp must be valid ISO 8601, not Z+00:00.',
    );
  });

  test('local and missing timestamp exports retain their representation', () {
    final local = DateTime(2026, 1, 15, 12, 0, 0, 123, 456);
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs().toString().padLeft(2, '0');
    final minutes = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final exported = toIsoWithOffset(local);
    expect(exported, '2026-01-15T12:00:00.123456$sign$hours:$minutes');
    expect(
      DateTime.parse(exported).microsecondsSinceEpoch,
      local.microsecondsSinceEpoch,
    );
    expect(toIsoWithOffset(null), '');
  });

  test('all seven UTC payload fields are valid and existing IDs survive', () {
    final instant = DateTime.utc(2026, 1, 15, 12, 0, 0, 123, 456);
    const trackingId = '2026-01-15T12:00:00.123456Z+00:00_tracking';
    const labelingId = '2026-01-15T12:00:00.123456Z+00:00_labeling';
    final sample = trackingFixture().runPoints.first;
    final tracking =
        Run(
          id: trackingId,
          name: 'Synthetic UTC tracking',
          startTime: instant,
          endTime: instant,
          isSynced: false,
          vehicleType: 'Bike',
          runPoints: [
            RunPoint(
              timestamp: instant,
              location: sample.location,
              vibrationSpec: sample.vibrationSpec,
              speed: sample.speed,
              vibMagnitude: sample.vibMagnitude,
            ),
          ],
        ).toJson();
    final labeling =
        Run(
          id: labelingId,
          name: 'Synthetic UTC labeling',
          startTime: instant,
          endTime: instant,
          isSynced: false,
          runType: RunType.labeling,
          labelEvents: [LabelEvent(tClient: instant, label: RoadLabel.good)],
          labeledPoints: [
            LabeledPoint(
              timestamp: instant,
              location: sample.location,
              label: RoadLabel.good,
              isPothole: false,
            ),
          ],
        ).toJson();
    final fields = [
      tracking['startTime'],
      tracking['endTime'],
      tracking['points'][0]['timestamp'],
      labeling['startTime'],
      labeling['endTime'],
      labeling['labeledPoints'][0]['timestamp'],
      labeling['labelEvents'][0]['tClient'],
    ];
    expect(fields, everyElement('2026-01-15T12:00:00.123456+00:00'));
    for (final value in fields) {
      expect(
        DateTime.parse(value as String).microsecondsSinceEpoch,
        instant.microsecondsSinceEpoch,
      );
    }
    expect(tracking['id'], trackingId);
    expect(labeling['id'], labelingId);
  });

  test('point copies truncate only sub-millisecond precision', () {
    for (final isUtc in [true, false]) {
      for (final microseconds in [0, 456, 987]) {
        final instant =
            isUtc
                ? DateTime.utc(2026, 1, 15, 12, 0, 0, 123, microseconds)
                : DateTime(2026, 1, 15, 12, 0, 0, 123, microseconds);
        // Independently chosen contract: retain .123 seconds, never round up.
        final expectedTime = instant.subtract(
          Duration(microseconds: microseconds),
        );
        final run = trackingFixture();
        final original = run.runPoints.first;
        final precise = RunPoint(
          timestamp: instant,
          location: original.location,
          vibrationSpec: original.vibrationSpec,
          speed: original.speed,
          vibMagnitude: original.vibMagnitude,
        );
        run.runPoints[0] = precise;
        final before = jsonEncode(run.toJson());
        final expected = expectedTrackingJson();
        final expectedPoint =
            (expected['points'] as List).first as Map<String, Object?>;
        expectedPoint['timestamp'] = expectedTime.toUtc().toIso8601String();
        final copiedRun = run.copy();
        for (final copied in [precise.copy(), copiedRun.runPoints.first]) {
          expect(
            copied.timestamp.microsecondsSinceEpoch,
            expectedTime.microsecondsSinceEpoch,
          );
          // Tracking copies may use local representation; the exported instant
          // must remain exact at the stored millisecond precision.
          expect(normalizeWireDates(copied.toJson()), expectedPoint);
        }
        expect(normalizeWireDates(copiedRun.toJson()), expected);
        expect(jsonEncode(run.toJson()), before);
        expect(
          precise.timestamp.microsecondsSinceEpoch,
          instant.microsecondsSinceEpoch,
        );
      }
    }
  });

  test('labeling copies retain milliseconds and timezone', () {
    for (final isUtc in [true, false]) {
      for (final microseconds in [0, 456, 987]) {
        final instant =
            isUtc
                ? DateTime.utc(2026, 1, 15, 12, 0, 0, 123, microseconds)
                : DateTime(2026, 1, 15, 12, 0, 0, 123, microseconds);
        final expectedTime = instant.subtract(
          Duration(microseconds: microseconds),
        );
        final expectedTimestamp = expectedTime.toUtc().toIso8601String();
        final expectedEvent = {'tClient': expectedTimestamp, 'label': 'bad'};
        final expectedPoint = {
          'timestamp': expectedTimestamp,
          'location': {'lat': 0.001, 'lon': 0.002},
          'label': 'bad',
          'isPothole': true,
        };
        final expected =
            expectedLabelingJson()
              ..['labelEvents'] = [expectedEvent]
              ..['labeledPoints'] = [expectedPoint];
        final run = labelingFixture();
        final event = LabelEvent(tClient: instant, label: RoadLabel.bad);
        final point = LabeledPoint(
          timestamp: instant,
          location: run.labeledPoints.first.location,
          label: RoadLabel.bad,
          isPothole: true,
        );
        run.labelEvents = [event];
        run.labeledPoints = [point];
        final before = jsonEncode(run.toJson());
        final copiedRun = run.copy();
        final copiedEvent = event.copy();
        final copiedPoint = point.copy();
        for (final copiedTime in [
          copiedEvent.tClient,
          copiedPoint.timestamp,
          copiedRun.labelEvents.first.tClient,
          copiedRun.labeledPoints.first.timestamp,
        ]) {
          expect(
            copiedTime.microsecondsSinceEpoch,
            expectedTime.microsecondsSinceEpoch,
          );
          expect(copiedTime.isUtc, instant.isUtc);
        }
        expect(normalizeWireDates(copiedEvent.toJson()), expectedEvent);
        expect(normalizeWireDates(copiedPoint.toJson()), expectedPoint);
        expect(normalizeWireDates(copiedRun.toJson()), expected);
        expect(jsonEncode(run.toJson()), before);
        expect(
          event.tClient.microsecondsSinceEpoch,
          instant.microsecondsSinceEpoch,
        );
        expect(
          point.timestamp.microsecondsSinceEpoch,
          instant.microsecondsSinceEpoch,
        );
      }
    }
  });
}
