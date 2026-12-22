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

part of 'label.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class LabelEventAdapter extends TypeAdapter<LabelEvent> {
  @override
  final int typeId = 6;

  @override
  LabelEvent read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LabelEvent(
      tClient: fields[0] as DateTime,
      label: fields[1] as RoadLabel,
    );
  }

  @override
  void write(BinaryWriter writer, LabelEvent obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.tClient)
      ..writeByte(1)
      ..write(obj.label);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LabelEventAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class LabeledPointAdapter extends TypeAdapter<LabeledPoint> {
  @override
  final int typeId = 7;

  @override
  LabeledPoint read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LabeledPoint(
      timestamp: fields[0] as DateTime,
      location: fields[1] as LocationSpec,
      label: fields[2] as RoadLabel,
      isPothole: fields[3] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, LabeledPoint obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.timestamp)
      ..writeByte(1)
      ..write(obj.location)
      ..writeByte(2)
      ..write(obj.label)
      ..writeByte(3)
      ..write(obj.isPothole);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LabeledPointAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class RoadLabelAdapter extends TypeAdapter<RoadLabel> {
  @override
  final int typeId = 5;

  @override
  RoadLabel read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return RoadLabel.good;
      case 1:
        return RoadLabel.medium;
      case 2:
        return RoadLabel.bad;
      default:
        return RoadLabel.good;
    }
  }

  @override
  void write(BinaryWriter writer, RoadLabel obj) {
    switch (obj) {
      case RoadLabel.good:
        writer.writeByte(0);
        break;
      case RoadLabel.medium:
        writer.writeByte(1);
        break;
      case RoadLabel.bad:
        writer.writeByte(2);
        break;
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoadLabelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
