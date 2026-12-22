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

import 'dart:math';

import 'package:hive/hive.dart';
import '../utils/time_utils.dart';
import '../models/dimension_spec.dart';
import '../models/location_spec.dart';

part 'run_point.g.dart';

extension RunPointCopy on RunPoint {
  RunPoint copy() {
    return RunPoint(
      timestamp: copyAtMillisecondPrecision(timestamp, isUtc: false),
      location: location.copy(),
      vibrationSpec: vibrationSpec.copy(),
      vibMagnitude: vibMagnitude,
      speed: speed,
    );
  }
}

@HiveType(typeId: 1)
class RunPoint extends HiveObject {
  @HiveField(0)
  final DateTime timestamp;

  @HiveField(1)
  final LocationSpec location;

  @HiveField(2)
  final DimensionalSpec vibrationSpec;

  @HiveField(3)
  final double speed;

  @HiveField(4)
  final double vibMagnitude;

  RunPoint({
    required this.timestamp,
    required this.location,
    required this.vibrationSpec,
    required this.speed,
    required this.vibMagnitude,
  });

  String toPrint() {
    return ("Point:"
        "\nTime: ${timestamp.toString().split('.').first}"
        "\nLocation: ${location.toString()}"
        "\nVibration specs: ${vibrationSpec.toString()}"
        "\nVibration magnitude: $vibMagnitude"
        "\nSpeed: $speed");
  }

  Map<String, dynamic> toJson() => {
    'timestamp': toIsoWithOffset(timestamp),
    'speed': speed,
    'location': location.toJson(),
    'vibration': vibrationSpec.toJson(),
    'magnitude': vibMagnitude,
  };

  String getVibMagnitude() {
    final withoutGravity = max(0, vibMagnitude - 9.813);
    return '${withoutGravity.toStringAsFixed(2)} m/s²';
  }
}
