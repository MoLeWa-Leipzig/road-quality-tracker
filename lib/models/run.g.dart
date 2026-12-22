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

part of 'run.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class RunAdapter extends TypeAdapter<Run> {
  @override
  final int typeId = 0;

  @override
  Run read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Run(
      name: fields[0] as String,
      id: fields[1] as String,
      startTime: fields[2] as DateTime,
      endTime: fields[3] as DateTime?,
      isSynced: fields[5] as bool,
      tags: (fields[7] as List?)?.cast<String>(),
      runType: fields[8] as RunType?,
      vehicleType: fields[6] as String?,
      runPoints: (fields[4] as List?)?.cast<RunPoint>(),
      labelEvents: (fields[9] as List?)?.cast<LabelEvent>(),
      labeledPoints: (fields[10] as List?)?.cast<LabeledPoint>(),
    );
  }

  @override
  void write(BinaryWriter writer, Run obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.name)
      ..writeByte(1)
      ..write(obj.id)
      ..writeByte(2)
      ..write(obj.startTime)
      ..writeByte(3)
      ..write(obj.endTime)
      ..writeByte(5)
      ..write(obj.isSynced)
      ..writeByte(7)
      ..write(obj.tags)
      ..writeByte(8)
      ..write(obj.runType)
      ..writeByte(6)
      ..write(obj.vehicleType)
      ..writeByte(4)
      ..write(obj.runPoints)
      ..writeByte(9)
      ..write(obj.labelEvents)
      ..writeByte(10)
      ..write(obj.labeledPoints);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RunAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class RunTypeAdapter extends TypeAdapter<RunType> {
  @override
  final int typeId = 8;

  @override
  RunType read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return RunType.tracking;
      case 1:
        return RunType.labeling;
      default:
        return RunType.tracking;
    }
  }

  @override
  void write(BinaryWriter writer, RunType obj) {
    switch (obj) {
      case RunType.tracking:
        writer.writeByte(0);
        break;
      case RunType.labeling:
        writer.writeByte(1);
        break;
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RunTypeAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
