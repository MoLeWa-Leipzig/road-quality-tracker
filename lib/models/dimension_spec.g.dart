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

part of 'dimension_spec.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class DimensionalSpecAdapter extends TypeAdapter<DimensionalSpec> {
  @override
  final int typeId = 3;

  @override
  DimensionalSpec read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DimensionalSpec(
      type: fields[0] as String,
      xCoordinate: fields[1] as double,
      yCoordinate: fields[2] as double,
      zCoordinate: fields[3] as double,
    );
  }

  @override
  void write(BinaryWriter writer, DimensionalSpec obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.type)
      ..writeByte(1)
      ..write(obj.xCoordinate)
      ..writeByte(2)
      ..write(obj.yCoordinate)
      ..writeByte(3)
      ..write(obj.zCoordinate);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DimensionalSpecAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
