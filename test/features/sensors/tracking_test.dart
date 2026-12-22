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

import 'dart:math' show sqrt1_2;

import 'package:flutter_test/flutter_test.dart';
import 'package:location/location.dart';
import 'package:road_quality_tracker/models/sensor_snapshot.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../support/fixtures.dart';
import '../../support/quiet_logger.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RunTracker tracker;
  setUp(() => tracker = RunTracker.create(QuietLogger()));
  tearDown(() => tracker.dispose());

  test('speed conversion, threshold, smoothing and missing input', () {
    expect(tracker.saveNewSpeed(LocationData.fromMap({'speed': 10.0})), isTrue);
    expect(tracker.currentRawSpeed.value, 36);
    tracker.saveNewSpeed(LocationData.fromMap({'speed': 0.1}));
    expect(tracker.currentRawSpeed.value, closeTo(3.6, 1e-9));
    tracker.clearSensorSnapshots();
    tracker.saveNewSpeed(LocationData.fromMap({'speed': 0.1}));
    expect(tracker.currentRawSpeed.value, 0);
    expect(tracker.saveNewSpeed(LocationData.fromMap({})), isFalse);
    expect(tracker.currentRawSpeed.value, isNull);
    expect(
      tracker.saveNewLocation(LocationData.fromMap({'latitude': 1.0})),
      isFalse,
    );
    expect(tracker.currentRawLocation.value, isNull);
  });

  test('identity rotation and peak produce the correct recorded point', () {
    tracker.activeRun = trackingFixture()..runPoints.clear();
    tracker.onQuaternionEvent([0, 0, 0, 1]);
    tracker.saveNewLocation(
      LocationData.fromMap({'latitude': 0.001, 'longitude': 0.002}),
    );
    tracker.saveNewSpeed(LocationData.fromMap({'speed': 10.0}));
    tracker.onVibrationEvent(AccelerometerEvent(3, 4, 0, DateTime.now()));
    tracker.onVibrationEvent(AccelerometerEvent(1, 0, 0, DateTime.now()));
    final point = tracker.addNewPoint()!;
    expect(point.vibMagnitude, closeTo(5, 1e-9));
    expect(point.vibrationSpec.toJson(), {'x': 3.0, 'y': 4.0, 'z': 0.0});
    expect(point.speed, 36);
    expect(point.location.toJson(), {'lat': 0.001, 'lon': 0.002});
    expect(tracker.activeRun!.runPoints, [point]);
    expect(tracker.lastPoint.value, point);
    expect(
      tracker.addNewPoint(),
      isNull,
      reason: 'Consumed measurements cannot be reused.',
    );
  });

  test('a 90-degree rotation about Z preserves acceleration magnitude', () {
    tracker.onQuaternionEvent([0, 0, sqrt1_2, sqrt1_2]);
    tracker.onNewLocationPoint(
      LocationData.fromMap({
        'latitude': 0.001,
        'longitude': 0.002,
        'speed': 10.0,
      }),
    );
    tracker.onVibrationEvent(AccelerometerEvent(3, 4, 12, DateTime.now()));

    final point = tracker.addNewPoint()!;
    expect(point.vibrationSpec.xCoordinate, closeTo(-4, 1e-9));
    expect(point.vibrationSpec.yCoordinate, closeTo(3, 1e-9));
    expect(point.vibrationSpec.zCoordinate, closeTo(12, 1e-9));
    expect(point.vibMagnitude, closeTo(13, 1e-9));
  });

  test('missing and stale measurements do not emit a point', () {
    expect(tracker.addNewPoint(), isNull);
    tracker.saveNewLocation(
      LocationData.fromMap({'latitude': 0.001, 'longitude': 0.002}),
    );
    tracker.saveNewSpeed(LocationData.fromMap({'speed': 10.0}));
    expect(tracker.addNewPoint(), isNull, reason: 'No vibration available.');
    tracker.onVibrationEvent(AccelerometerEvent(3, 4, 0, DateTime.now()));
    final future = DateTime.now().add(const Duration(seconds: 5));
    expect(tracker.hasAllMeasurementsNeeded(future), isFalse);
  });

  test('freshness includes threshold and rejects missing or older values', () {
    final t = DateTime.utc(2026, 1, 15);
    final snapshot = SensorSnapshot<double>(value: 5, timestamp: t);
    const maxAge = Duration(seconds: 1);
    expect(snapshot.isFresh(maxAge, t.add(maxAge)), isTrue);
    expect(
      snapshot.isFresh(maxAge, t.add(const Duration(milliseconds: 1001))),
      isFalse,
    );
    expect(snapshot.clear().isFresh(maxAge, t), isFalse);
    expect(SensorSnapshot<double>(value: 5).isFresh(maxAge, t), isFalse);
  });
}
