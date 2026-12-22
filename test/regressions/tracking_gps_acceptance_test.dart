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
import 'package:location/location.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../support/quiet_logger.dart';

class _TrackingLogger extends QuietLogger {
  final events = <String>[];

  @override
  void logEvent(String message, {DateTime? ts}) => events.add(message);

  @override
  void logPoint(DateTime timestamp) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RunTracker tracker;
  late _TrackingLogger logger;
  setUp(() {
    logger = _TrackingLogger();
    tracker = RunTracker.create(logger);
  });
  tearDown(() {
    RunTracker.runIsActive.value = false;
    tracker.dispose();
  });

  test('an incomplete fix invalidates the location buffered before a run', () {
    tracker.onNewLocationPoint(
      LocationData.fromMap({
        'latitude': 0.001,
        'longitude': 0.002,
        'speed': 10.0,
      }),
    );
    tracker.onVibrationEvent(AccelerometerEvent(3, 4, 0, DateTime.now()));
    expect(tracker.hasAllMeasurementsNeeded(DateTime.now()), isTrue);

    tracker.onNewLocationPoint(LocationData.fromMap({'speed': 5.0}));
    expect(tracker.currentRawSpeed.value, isNull);
    // A fresh speed alone must not make the previous position usable again.
    tracker.saveNewSpeed(LocationData.fromMap({'speed': 5.0}));
    expect(tracker.hasAllMeasurementsNeeded(DateTime.now()), isFalse);
  });

  test('fresh speed and vibration cannot revive a stale location', () async {
    final fix = LocationData.fromMap({'latitude': 0.001, 'longitude': 0.002});
    tracker.saveNewLocation(fix);
    await Future<void>.delayed(
      Duration(milliseconds: RunTracker.samplingIntervalMs + 1),
    );

    tracker.saveNewSpeed(LocationData.fromMap({'speed': 10.0}));
    tracker.onVibrationEvent(AccelerometerEvent(3, 4, 0, DateTime.now()));
    expect(tracker.hasAllMeasurementsNeeded(DateTime.now()), isFalse);

    tracker.saveNewLocation(fix);
    expect(tracker.hasAllMeasurementsNeeded(DateTime.now()), isTrue);
  });

  test('tracking logs success only after a point is recorded', () {
    const success = 'Added new point to the Run.';
    tracker.activeRun = Run.createTracking(DateTime.now(), 'Car');
    RunTracker.runIsActive.value = true;
    final fix = LocationData.fromMap({
      'latitude': 0.001,
      'longitude': 0.002,
      'speed': 10.0,
    });

    tracker.onNewLocationPoint(fix);
    expect(logger.events, isNot(contains(success)));

    tracker.onVibrationEvent(AccelerometerEvent(3, 4, 0, DateTime.now()));
    tracker.onNewLocationPoint(fix);
    expect(logger.events, contains(success));
  });

  for (final missing in ['latitude', 'longitude']) {
    test('tracking skips a fix without $missing and recovers', () {
      final run = Run.createTracking(DateTime.now(), 'Car');
      tracker.activeRun = run;
      RunTracker.runIsActive.value = true;

      void sample(Map<String, double> fix) {
        tracker.onVibrationEvent(AccelerometerEvent(3, 4, 0, DateTime.now()));
        tracker.onNewLocationPoint(LocationData.fromMap(fix));
      }

      sample({'latitude': 0.001, 'longitude': 0.002, 'speed': 10.0});
      final first = run.runPoints.single;

      sample(
        {'latitude': 0.003, 'longitude': 0.004, 'speed': 5.0}..remove(missing),
      );
      expect(run.runPoints, [first]);
      expect(tracker.lastPoint.value, same(first));
      expect(tracker.currentRawLocation.value, isNull);

      sample({'latitude': 0.005, 'longitude': 0.006, 'speed': 10.0});
      expect(run.runPoints, hasLength(2));
      expect(run.runPoints.last.location.toJson(), {
        'lat': 0.005,
        'lon': 0.006,
      });
      expect(run.runPoints.last.speed, 36);
    });
  }
}
