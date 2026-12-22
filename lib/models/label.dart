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

import 'package:hive/hive.dart';
import 'package:road_quality_tracker/utils/time_utils.dart';
import '../models/location_spec.dart';

part 'label.g.dart';

@HiveType(typeId: 5)
enum RoadLabel {
  @HiveField(0)
  good,
  @HiveField(1)
  medium,
  @HiveField(2)
  bad,
}

extension RoadLabelX on RoadLabel {
  String get key => switch (this) {
    RoadLabel.good => 'good',
    RoadLabel.medium => 'medium',
    RoadLabel.bad => 'bad',
  };

  static RoadLabel fromKey(String s) {
    switch (s.toLowerCase()) {
      case 'good':
        return RoadLabel.good;
      case 'medium':
        return RoadLabel.medium;
      case 'bad':
        return RoadLabel.bad;
      default:
        return RoadLabel.good;
    }
  }
}

/// A discrete UI state change event (button tap) with device-time stamp.
@HiveType(typeId: 6)
class LabelEvent extends HiveObject {
  @HiveField(0)
  final DateTime tClient;

  @HiveField(1)
  final RoadLabel label;

  LabelEvent({required this.tClient, required this.label});

  LabelEvent copy() => LabelEvent(
    tClient: copyAtMillisecondPrecision(tClient, isUtc: tClient.isUtc),
    label: label,
  );

  Map<String, dynamic> toJson() => {
    'tClient': toIsoWithOffset(tClient),
    'label': label.key,
  };

  @override
  String toString() =>
      'LabelEvent(tClient=${tClient.toIso8601String()}, label=${label.key})';
}

/// A GPS sample after applying the current label
@HiveType(typeId: 7)
class LabeledPoint extends HiveObject {
  @HiveField(0)
  final DateTime timestamp;

  @HiveField(1)
  final LocationSpec location;

  @HiveField(2)
  final RoadLabel label;

  @HiveField(3)
  final bool isPothole;

  LabeledPoint({
    required this.timestamp,
    required this.location,
    required this.label,
    required this.isPothole,
  });

  LabeledPoint copy() => LabeledPoint(
    timestamp: copyAtMillisecondPrecision(timestamp, isUtc: timestamp.isUtc),
    location: location.copy(),
    label: label,
    isPothole: isPothole,
  );

  Map<String, dynamic> toJson() => {
    'timestamp': toIsoWithOffset(timestamp),
    'location': location.toJson(),
    'label': label.key,
    'isPothole': isPothole,
  };

  @override
  String toString() =>
      'LabeledPoint(time=${timestamp.toIso8601String()}, loc=$location, label=${label.key}, isPothole=$isPothole)';
}

/// A temporary buffer type used in Labeling before a point is labeled
class GpsPoint {
  final DateTime timestamp;
  final LocationSpec location;
  final double? speed; // optional

  const GpsPoint({required this.timestamp, required this.location, this.speed});
}
