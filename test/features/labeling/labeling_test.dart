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

GpsPoint gps(DateTime timestamp, double latitude) => GpsPoint(
  timestamp: timestamp,
  location: LocationSpec(latitude: latitude, longitude: 0.002),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LabelingController controller;
  setUp(() => controller = LabelingController());
  tearDown(() async {
    await controller.dispose();
    LabelingController.activeRunId.value = null;
    controller.sessionActive.dispose();
    controller.isPaused.dispose();
    controller.isReady.dispose();
    controller.currentRawLocation.dispose();
    controller.currentLabel.dispose();
    controller.lastActionTimestamp.dispose();
    controller.lastSavedPoint.dispose();
    controller.lastSavedPointIndex.dispose();
  });

  test('selected labels apply to GPS and repeated selection adds no event', () {
    final run = controller.startRun();
    final base = DateTime.now().subtract(const Duration(seconds: 20));
    controller.selectLabel(RoadLabel.good);
    controller.selectLabel(RoadLabel.good);
    controller.onGpsPoint(gps(base, 0.001));
    controller.selectLabel(RoadLabel.bad);
    controller.onGpsPoint(gps(base.add(const Duration(seconds: 1)), 0.002));
    expect(run.labelEvents.map((e) => e.label), [
      RoadLabel.good,
      RoadLabel.bad,
    ]);
    expect(run.labeledPoints.map((p) => p.label), [
      RoadLabel.good,
      RoadLabel.bad,
    ]);
    expect(run.labeledPoints.map((p) => p.location.latitude), [0.001, 0.002]);
    expect(controller.lastSavedPointIndex.value, 2);
  });

  test('pause skips GPS and resume records again', () {
    final run = controller.startRun();
    controller.selectLabel(RoadLabel.medium);
    final base = DateTime.now().subtract(const Duration(seconds: 20));
    controller.togglePause();
    expect(controller.isPaused.value, isTrue);
    controller.onGpsPoint(gps(base, 0.001));
    expect(run.labeledPoints, isEmpty);
    controller.togglePause();
    controller.onGpsPoint(gps(base.add(const Duration(seconds: 1)), 0.002));
    expect(controller.paused, isFalse);
    expect(run.labeledPoints.single.location.latitude, 0.002);
  });

  test('pothole and undo preserve the selected label and other points', () {
    final run = controller.startRun();
    expect(controller.addPotholeEvent(), isFalse, reason: 'No location yet.');
    controller.selectLabel(RoadLabel.good);
    controller.onGpsPoint(
      gps(DateTime.now().subtract(const Duration(seconds: 20)), 0.001),
    );
    expect(controller.addPotholeEvent(), isFalse, reason: 'Stale GPS fix.');
    controller.onGpsPoint(gps(DateTime.now(), 0.002));
    expect(controller.addPotholeEvent(), isTrue);
    expect(run.labeledPoints.length, 2);
    expect(run.labeledPoints.last.isPothole, isTrue);
    expect(run.labeledPoints.last.label, RoadLabel.bad);
    expect(controller.current, RoadLabel.good);
    expect(run.labelEvents.length, 1);
    expect(controller.undoLastChange(), UndoResult.pothole);
    expect(run.labeledPoints.single.isPothole, isFalse);
    expect(controller.current, RoadLabel.good);
    expect(controller.lastSavedPointIndex.value, 1);
  });

  test('erase removes recent points and retains older recorded values', () {
    final run = controller.startRun();
    controller.selectLabel(RoadLabel.good);
    final now = DateTime.now();
    controller.onGpsPoint(
      gps(now.subtract(const Duration(seconds: 60)), 0.001),
    );
    controller.onGpsPoint(gps(now.subtract(const Duration(seconds: 2)), 0.002));
    controller.eraseLast(const Duration(seconds: 30));
    expect(run.labeledPoints.single.location.latitude, 0.001);
    expect(controller.lastSavedPointIndex.value, 1);
    expect(controller.currentLabel.value, RoadLabel.good);
  });

  test('ending flushes pending labeled GPS and resets active state', () async {
    // A large offset creates a deterministic pending sample without sleeping.
    controller.offset = const Duration(minutes: 1);
    final run = controller.startRun();
    controller.selectLabel(RoadLabel.medium);
    final point = gps(
      DateTime.now().subtract(const Duration(seconds: 1)),
      0.001,
    );
    controller.onGpsPoint(point);
    expect(run.labeledPoints, isEmpty);
    final completed = await controller.endRun();
    expect(completed?.toJson(), run.toJson());
    expect(completed!.labeledPoints.single.timestamp, point.timestamp);
    expect(completed.endTime, point.timestamp);
    expect(controller.activeRun, isNull);
    expect(controller.sessionActive.value, isFalse);
    expect(LabelingController.activeRunId.value, isNull);
    expect(controller.lastSavedPoint.value, isNull);
  });
}
