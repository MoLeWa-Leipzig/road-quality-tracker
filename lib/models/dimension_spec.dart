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

part 'dimension_spec.g.dart';

extension DimensionalSpecCopy on DimensionalSpec {
  DimensionalSpec copy() {
    return DimensionalSpec(
      type: type,
      xCoordinate: xCoordinate,
      yCoordinate: yCoordinate,
      zCoordinate: zCoordinate,
    );
  }
}

@HiveType(typeId: 3)
class DimensionalSpec extends HiveObject {
  @HiveField(0)
  final String type;
  @HiveField(1)
  final double xCoordinate;
  @HiveField(2)
  final double yCoordinate;
  @HiveField(3)
  final double zCoordinate;

  DimensionalSpec({
    required this.type,
    required this.xCoordinate,
    required this.yCoordinate,
    required this.zCoordinate,
  });

  @override
  String toString() {
    return "$type<x: $xCoordinate, y: $yCoordinate, z: $zCoordinate>";
  }

  String toPrint() {
    return "$type: \n\t x: $xCoordinate \n\t y: $yCoordinate \n\t z: $zCoordinate";
  }

  Map<String, dynamic> toJson() => {
    'x': xCoordinate,
    'y': yCoordinate,
    'z': zCoordinate,
  };
}
