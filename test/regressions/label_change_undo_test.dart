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

import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/location_spec.dart';
import 'package:road_quality_tracker/services/label_controller.dart';

GpsPoint _gps(DateTime ts, double latitude) => GpsPoint(
  timestamp: ts,
  location: LocationSpec(latitude: latitude, longitude: 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LabelingController controller;

  setUp(
    () =>
        controller = LabelingController(eraseWindow: const Duration(hours: 1)),
  );
  tearDown(() async {
    await controller.dispose();
    LabelingController.activeRunId.value = null;
  });

  test(
    'undo restores the previous label and keeps points outside the window',
    () {
      final run = controller.startRun();
      final now = DateTime.now();
      controller.selectLabel(RoadLabel.medium);
      final previousAction = controller.lastActionTimestamp.value;
      controller.onGpsPoint(_gps(now.subtract(const Duration(hours: 3)), 1));
      controller.selectLabel(RoadLabel.bad);
      controller.onGpsPoint(_gps(now.subtract(const Duration(hours: 2)), 2));
      controller.onGpsPoint(_gps(now.subtract(const Duration(minutes: 2)), 3));
      controller.onGpsPoint(_gps(now.subtract(const Duration(minutes: 1)), 4));
      expect(run.labeledPoints.map((p) => p.location.latitude), [1, 2, 3, 4]);

      expect(controller.undoLastChange(), UndoResult.label);
      expect(controller.currentLabel.value, RoadLabel.medium);
      expect(controller.lastActionTimestamp.value, previousAction);
      expect(run.labelEvents.map((e) => e.label), [RoadLabel.medium]);
      expect(run.labeledPoints.map((p) => p.location.latitude), [1, 2]);
      expect(controller.recentLabeled.map((p) => p.location.latitude), [1, 2]);
      expect(controller.lastSavedPoint.value?.location.latitude, 2);
      expect(controller.lastSavedPointIndex.value, 2);
    },
  );

  test('undo removes only the newest matching non-pothole point', () {
    final run = controller.startRun();
    final ts = DateTime.now().subtract(const Duration(minutes: 1));
    controller.selectLabel(RoadLabel.bad);
    controller.onGpsPoint(_gps(ts, 1));

    // Distinct latitudes identify each row even when its timestamp is shared.
    LabeledPoint point(
      double latitude, {
      DateTime? time,
      RoadLabel label = RoadLabel.bad,
      bool pothole = false,
    }) => LabeledPoint(
      timestamp: time ?? ts,
      location: LocationSpec(latitude: latitude, longitude: 1),
      label: label,
      isPothole: pothole,
    );
    run.labeledPoints.addAll([
      point(2),
      point(3, label: RoadLabel.good),
      point(4, pothole: true),
      point(5, time: ts.add(const Duration(seconds: 1))),
    ]);

    expect(controller.undoLastChange(), UndoResult.label);
    expect(run.labeledPoints.map((p) => p.location.latitude), [1, 3, 4, 5]);
    expect(controller.lastSavedPointIndex.value, 4);
    expect(controller.lastSavedPoint.value?.location.latitude, 5);
    expect(controller.recentLabeled, isEmpty);
    expect(run.labelEvents, isEmpty);
    expect(controller.currentLabel.value, isNull);
    expect(controller.lastActionTimestamp.value, isNull);
    expect(controller.undoLastChange(), UndoResult.none);
  });
}
