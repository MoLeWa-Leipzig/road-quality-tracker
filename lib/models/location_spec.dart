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

part 'location_spec.g.dart';

extension LocationSpecCopy on LocationSpec {
  LocationSpec copy() {
    return LocationSpec(latitude: latitude, longitude: longitude);
  }
}

@HiveType(typeId: 2)
class LocationSpec extends HiveObject {
  @HiveField(0)
  final double latitude;
  @HiveField(1)
  final double longitude;

  LocationSpec({required this.latitude, required this.longitude});

  @override
  String toString() {
    return "Location <lat: ${latitude.toStringAsFixed(6)}, long: ${longitude.toStringAsFixed(6)}>";
  }

  String toPrint() {
    return "Location: \n\t latitude: ${latitude.toStringAsFixed(6)} \n\t longitude: ${longitude.toStringAsFixed(6)}";
  }

  Map<String, dynamic> toJson() => {'lat': latitude, 'lon': longitude};
}
