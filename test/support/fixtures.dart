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

// Entirely invented test data. Never derived from a person or recorded trip.
import 'package:road_quality_tracker/models/dimension_spec.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/location_spec.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_point.dart';

final fixtureTime = DateTime(2026, 1, 15, 12);

Run trackingFixture({
  String id = 'tracking-a',
  String name = 'Synthetic ride',
}) {
  return Run(
    id: id,
    name: name,
    startTime: fixtureTime,
    endTime: fixtureTime.add(const Duration(seconds: 2)),
    isSynced: false,
    runType: RunType.tracking,
    vehicleType: 'Bike',
    tags: ['Synthetic', 'Smooth'],
    runPoints: [
      RunPoint(
        timestamp: fixtureTime.add(const Duration(seconds: 1)),
        location: LocationSpec(latitude: 0.001, longitude: 0.002),
        vibrationSpec: DimensionalSpec(
          type: 'Vibration',
          xCoordinate: 3,
          yCoordinate: 4,
          zCoordinate: 0,
        ),
        speed: 36,
        vibMagnitude: 5,
      ),
      RunPoint(
        timestamp: fixtureTime.add(const Duration(seconds: 2)),
        location: LocationSpec(latitude: 0.003, longitude: 0.004),
        vibrationSpec: DimensionalSpec(
          type: 'Vibration',
          xCoordinate: 0,
          yCoordinate: 0,
          zCoordinate: 9.813,
        ),
        speed: 18,
        vibMagnitude: 9.813,
      ),
    ],
  );
}

Run labelingFixture() => Run(
  id: 'labeling-a',
  name: 'Synthetic labels',
  startTime: fixtureTime,
  endTime: fixtureTime.add(const Duration(seconds: 2)),
  isSynced: false,
  runType: RunType.labeling,
  tags: ['Synthetic'],
  labelEvents: [
    LabelEvent(tClient: fixtureTime, label: RoadLabel.good),
    LabelEvent(
      tClient: fixtureTime.add(const Duration(seconds: 1)),
      label: RoadLabel.bad,
    ),
  ],
  labeledPoints: [
    LabeledPoint(
      timestamp: fixtureTime.add(const Duration(seconds: 1)),
      location: LocationSpec(latitude: 0.001, longitude: 0.002),
      label: RoadLabel.good,
      isPothole: false,
    ),
    LabeledPoint(
      timestamp: fixtureTime.add(const Duration(seconds: 2)),
      location: LocationSpec(latitude: 0.003, longitude: 0.004),
      label: RoadLabel.bad,
      isPothole: true,
    ),
  ],
);

// Compare instants independently of the machine's local timezone. The fixture
// deliberately uses a local wall time, just as user-created runs do.
String expectedInstant(int seconds) =>
    fixtureTime.add(Duration(seconds: seconds)).toUtc().toIso8601String();

// Parse exported dates, retaining the full field/value contract and rejecting
// invalid strings. Equivalent timezone representations denote the same instant.
Object? normalizeWireDates(Object? value) {
  const dateFields = {'startTime', 'endTime', 'timestamp', 'tClient'};
  if (value is Map) {
    return value.map(
      (key, child) => MapEntry(
        key,
        dateFields.contains(key) && child is String && child.isNotEmpty
            ? DateTime.parse(child).toUtc().toIso8601String()
            : normalizeWireDates(child),
      ),
    );
  }
  if (value is List) return value.map(normalizeWireDates).toList();
  return value;
}

// Independently written wire expectations; do not build these with toJson().
Map<String, Object?> expectedTrackingJson({
  String id = 'tracking-a',
  String name = 'Synthetic ride',
}) => {
  'id': id,
  'name': name,
  'runType': 'tracking',
  'startTime': expectedInstant(0),
  'endTime': expectedInstant(2),
  'tags': ['Synthetic', 'Smooth'],
  'vehicleType': 'Bike',
  'points': [
    {
      'timestamp': expectedInstant(1),
      'speed': 36.0,
      'location': {'lat': 0.001, 'lon': 0.002},
      'vibration': {'x': 3.0, 'y': 4.0, 'z': 0.0},
      'magnitude': 5.0,
    },
    {
      'timestamp': expectedInstant(2),
      'speed': 18.0,
      'location': {'lat': 0.003, 'lon': 0.004},
      'vibration': {'x': 0.0, 'y': 0.0, 'z': 9.813},
      'magnitude': 9.813,
    },
  ],
};

Map<String, Object?> expectedLabelingJson() => {
  'id': 'labeling-a',
  'name': 'Synthetic labels',
  'runType': 'labeling',
  'startTime': expectedInstant(0),
  'endTime': expectedInstant(2),
  'tags': ['Synthetic'],
  'labelEvents': [
    {'tClient': expectedInstant(0), 'label': 'good'},
    {'tClient': expectedInstant(1), 'label': 'bad'},
  ],
  'labeledPoints': [
    {
      'timestamp': expectedInstant(1),
      'location': {'lat': 0.001, 'lon': 0.002},
      'label': 'good',
      'isPothole': false,
    },
    {
      'timestamp': expectedInstant(2),
      'location': {'lat': 0.003, 'lon': 0.004},
      'label': 'bad',
      'isPothole': true,
    },
  ],
};
