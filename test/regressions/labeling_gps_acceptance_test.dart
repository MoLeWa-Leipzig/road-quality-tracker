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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final base = DateTime.utc(2020, 1, 1);
  GpsPoint sample(int milliseconds, double latitude, {DateTime? from}) =>
      GpsPoint(
        timestamp: (from ?? base).add(Duration(milliseconds: milliseconds)),
        location: LocationSpec(latitude: latitude, longitude: 1),
      );

  late LabelingController controller;
  setUp(
    () =>
        controller = LabelingController(
          minDt: const Duration(milliseconds: 200),
          minMoveMeters: 1,
        ),
  );
  tearDown(() async {
    await controller.dispose();
    LabelingController.activeRunId.value = null;
  });

  test(
    'labeling filters GPS by time and distance from the last accepted sample',
    () {
      final run = controller.startRun();
      controller.selectLabel(RoadLabel.good);
      controller.onGpsPoint(sample(0, 1));
      controller.onGpsPoint(sample(199, 2)); // Too soon even with a large move.
      controller.onGpsPoint(sample(200, 1.000001)); // Less than one metre.
      controller.onGpsPoint(sample(399, 1.000001));
      // At two intervals, even a nearby point is accepted.
      controller.onGpsPoint(sample(400, 1.000001));
      // A large move needs just one interval.
      controller.onGpsPoint(sample(600, 2));

      expect(
        run.labeledPoints.map(
          (p) => p.timestamp.difference(base).inMilliseconds,
        ),
        [0, 400, 600],
      );
      expect(run.labeledPoints.map((p) => p.location.latitude), [
        1,
        1.000001,
        2,
      ]);
    },
  );

  test('a display hold cannot extend the reaction window', () async {
    final run = controller.startRun();
    controller.selectLabel(RoadLabel.good);
    controller.holdOutput(const Duration(seconds: 5));
    final now = DateTime.now();
    controller.onGpsPoint(sample(-3000, 1, from: now));
    controller.onGpsPoint(sample(0, 2, from: now));

    controller.selectLabel(RoadLabel.bad);
    await controller.endRun();
    expect(run.labeledPoints.map((p) => p.label), [
      RoadLabel.good,
      RoadLabel.bad,
    ]);
  });

  test('a first rating does not reach back across a GPS gap', () async {
    final run = controller.startRun();
    controller.holdOutput(const Duration(seconds: 5));
    controller.onGpsPoint(sample(0, 1));
    controller.selectLabel(RoadLabel.good);
    await controller.endRun();
    expect(run.labeledPoints, isEmpty);
  });

  test(
    'a buffered pothole keeps its GPS timestamp and is saved once',
    () async {
      final run = controller.startRun();
      controller.selectLabel(RoadLabel.good);
      controller.holdOutput(const Duration(seconds: 1));
      final point = sample(-500, 1, from: DateTime.now());
      controller.onGpsPoint(point);
      expect(controller.addPotholeEvent(), isTrue);
      await controller.endRun();
      expect(run.labeledPoints.single.timestamp, point.timestamp);
      expect(run.labeledPoints.single.isPothole, isTrue);
    },
  );

  test('potholes require a recent fix and prefer accepted samples', () async {
    controller.onGpsPoint(sample(0, 1));
    final run = controller.startRun();
    expect(controller.addPotholeEvent(), isFalse);

    final now = DateTime.now();
    final accepted = sample(-200, 2, from: now);
    controller.onGpsPoint(accepted);
    controller.onGpsPoint(sample(-100, 3, from: now)); // Too soon to accept.
    expect(controller.addPotholeEvent(), isTrue);
    expect(run.labeledPoints.single.location.latitude, 2);
    expect(controller.gpsPointIsValid(accepted), isFalse);
    await controller.endRun();
    expect(controller.gpsPointIsValid(accepted), isTrue);
  });
}
