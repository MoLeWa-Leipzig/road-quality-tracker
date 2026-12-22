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

import 'package:road_quality_tracker/models/run_point.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/utils/time_utils.dart';
import 'dart:math';
import 'package:intl/intl.dart';
import 'package:hive/hive.dart';
import '../utils/app_log.dart';

part 'run.g.dart';

extension RunCopy on Run {
  Run copy() {
    return Run(
      id: id,
      name: name,
      startTime: startTime,
      endTime: endTime,
      vehicleType: vehicleType,
      runPoints: runPoints.map((p) => p.copy()).toList(),
      isSynced: isSynced,
      tags: tags.toList(),
      runType: runType,
      labelEvents: labelEvents.map((e) => e.copy()).toList(),
      labeledPoints: labeledPoints.map((p) => p.copy()).toList(),
    );
  }
}

@HiveType(typeId: 8)
enum RunType {
  @HiveField(0)
  tracking,
  @HiveField(1)
  labeling,
}

@HiveType(typeId: 0)
class Run extends HiveObject {
  static const _log = AppLog('Run');

  @HiveField(0)
  String name;

  @HiveField(1)
  final String id;

  @HiveField(2)
  final DateTime startTime;

  @HiveField(3)
  DateTime? endTime;

  @HiveField(5)
  bool isSynced;

  @HiveField(7)
  List<String> tags;

  @HiveField(8)
  RunType runType;

  // Tracking runs
  @HiveField(6)
  String? vehicleType;

  @HiveField(4)
  final List<RunPoint> runPoints;

  // Labeling runs
  @HiveField(9)
  List<LabelEvent> labelEvents;

  @HiveField(10)
  List<LabeledPoint> labeledPoints;

  Run({
    required this.name,
    required this.id,
    required this.startTime,
    this.endTime,
    required this.isSynced,
    List<String>? tags,
    RunType? runType,
    this.vehicleType,
    List<RunPoint>? runPoints,
    List<LabelEvent>? labelEvents,
    List<LabeledPoint>? labeledPoints,
  }) // hive backwards compatibility
  : tags = tags ?? <String>[],
       runType = runType ?? RunType.tracking,
       runPoints = runPoints ?? <RunPoint>[],
       labelEvents = labelEvents ?? <LabelEvent>[],
       labeledPoints = labeledPoints ?? <LabeledPoint>[] {
    // Type enforcement
    if (this.runType == RunType.tracking) {
      assert(vehicleType != null, 'Tracking runs require vehicleType');
      assert(
        this.labeledPoints.isEmpty && this.labelEvents.isEmpty,
        'Tracking runs must not contain labeling data',
      );
    } else {
      assert(
        this.runPoints.isEmpty,
        'Labeling runs must not contain tracking runPoints',
      );
      assert(
        vehicleType == null,
        'Labeling runs must not contain tracking vehicleType',
      );
    }
  }

  static String _createId(DateTime startTime) {
    final rand = Random(10218).nextInt(10000);
    return '${toIsoWithOffset(startTime)}_$rand';
  }

  static String _formatDefaultName(DateTime startTime) {
    return DateFormat('EEEE, dd.MM.yyyy HH:mm:ss').format(startTime);
  }

  factory Run.createTracking(DateTime startTime, String vehicleType) {
    final id = _createId(startTime);
    final String formatted = _formatDefaultName(startTime);

    _log.debug('Created tracking run.');
    return Run(
      name: formatted,
      id: id,
      startTime: startTime,
      isSynced: false,
      tags: const <String>[],
      runType: RunType.tracking,
      vehicleType: vehicleType,
      runPoints: <RunPoint>[],
      labelEvents: const <LabelEvent>[],
      labeledPoints: const <LabeledPoint>[],
    );
  }

  factory Run.createLabeling(DateTime startTime) {
    final id = _createId(startTime);
    final String formatted = _formatDefaultName(startTime);

    _log.debug('Created labeling session.');
    return Run(
      name: formatted,
      id: id,
      startTime: startTime,
      isSynced: false,
      tags: const <String>[],
      runType: RunType.labeling,
      vehicleType: null,
      runPoints: const <RunPoint>[],
      labelEvents: <LabelEvent>[],
      labeledPoints: <LabeledPoint>[],
    );
  }

  bool get isTracking => runType == RunType.tracking;
  bool get isLabeling => runType == RunType.labeling;

  DateTime? get _lastRecordedPointTime =>
      isTracking
          ? runPoints.lastOrNull?.timestamp
          : labeledPoints.lastOrNull?.timestamp;

  void setEndTime({DateTime? fallback}) {
    endTime = _lastRecordedPointTime ?? fallback ?? endTime ?? DateTime.now();
  }

  void addTrackedPoint(RunPoint point) {
    assert(isTracking, 'Only tracking runs can add RunPoints');
    runPoints.add(point);
  }

  void addLabelEvent(LabelEvent event) {
    assert(isLabeling, 'Only labeling runs can add LabelEvents');
    labelEvents.add(event);
  }

  void addLabeledPoint(LabeledPoint p) {
    assert(isLabeling, 'Only labeling runs can add LabeledPoints');
    labeledPoints.add(p);
  }

  void setName(String name) {
    this.name = name;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'runType': runType.name,
      'startTime': toIsoWithOffset(startTime),
      'endTime': toIsoWithOffset(endTime),
      'tags': tags,
      if (isTracking) ...{
        'vehicleType': vehicleType,
        'points': runPoints.map((p) => p.toJson()).toList(),
      },
      if (isLabeling) ...{
        'labelEvents': labelEvents.map((e) => e.toJson()).toList(),
        'labeledPoints': labeledPoints.map((p) => p.toJson()).toList(),
      },
    };
  }

  String getFormattedDuration({bool live = false}) {
    final end =
        live ? DateTime.now() : endTime ?? _lastRecordedPointTime ?? startTime;
    return _formatDuration(end.difference(startTime));
  }

  static String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes.toString().padLeft(2, '0')}m ${seconds.toString().padLeft(2, '0')}s';
    } else if (minutes > 0) {
      return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
    } else {
      return '${seconds}s';
    }
  }
}
