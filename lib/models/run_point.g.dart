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

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_point.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class RunPointAdapter extends TypeAdapter<RunPoint> {
  @override
  final int typeId = 1;

  @override
  RunPoint read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return RunPoint(
      timestamp: fields[0] as DateTime,
      location: fields[1] as LocationSpec,
      vibrationSpec: fields[2] as DimensionalSpec,
      speed: fields[3] as double,
      vibMagnitude: fields[4] as double,
    );
  }

  @override
  void write(BinaryWriter writer, RunPoint obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.timestamp)
      ..writeByte(1)
      ..write(obj.location)
      ..writeByte(2)
      ..write(obj.vibrationSpec)
      ..writeByte(3)
      ..write(obj.speed)
      ..writeByte(4)
      ..write(obj.vibMagnitude);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RunPointAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
