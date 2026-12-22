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

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:intl/intl.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/location_spec.dart';
import 'package:road_quality_tracker/models/run.dart';

import '../../support/fixtures.dart';
import '../../support/workflow_harness.dart';

void main() {
  timedWidgetTest(
    'labeling pause navigation and save persist the completed session',
    (tester) async {
      final h = WorkflowHarness();
      await h.open(tester);
      final other = trackingFixture(id: 'unrelated-tracking');
      final before = jsonEncode(other.toJson());
      await pumpIo(tester, () async {
        h.tracking.addRun(other);
        await Hive.box<Run>('runs').flush();
      });
      await h.startLabeling(tester);
      final id = h.controller.activeRun!.id;
      await tester.tap(find.text('Good'));
      await tester.pump();
      expect(h.controller.current, RoadLabel.good);
      // Explicit future inputs stay buffered until the real endRun force-flush.
      final now = DateTime.now();
      h.controller.onGpsPoint(
        GpsPoint(
          timestamp: now.add(const Duration(seconds: 2)),
          location: LocationSpec(latitude: 0.011, longitude: 0.012),
        ),
      );
      await tester.tap(find.text('Pause'));
      await tester.pump();
      h.controller.onGpsPoint(
        GpsPoint(
          timestamp: now.add(const Duration(seconds: 3)),
          location: LocationSpec(latitude: 0.021, longitude: 0.022),
        ),
      );
      await tester.tap(find.text('Resume'));
      await tester.pump();
      h.controller.onGpsPoint(
        GpsPoint(
          timestamp: now.add(const Duration(seconds: 4)),
          location: LocationSpec(latitude: 0.031, longitude: 0.032),
        ),
      );
      await h.tab(tester, 'History');
      expect(h.controller.sessionActive.value, isTrue);
      await h.tab(tester, 'Labeling');
      expect(find.text('End session'), findsOneWidget);
      await tester.tap(find.text('End session'));
      await tester.pump(const Duration(milliseconds: 300));
      final saveSession = find.widgetWithText(FilledButton, 'Save session');
      final saveButton = tester.widget<FilledButton>(saveSession);
      final colors = Theme.of(tester.element(saveSession)).colorScheme;
      expect(saveButton.style?.backgroundColor?.resolve({}), colors.tertiary);
      expect(saveButton.style?.foregroundColor?.resolve({}), colors.onTertiary);
      await tester.enterText(find.byType(TextField), 'label journey');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(saveSession);
      await tester.pump(const Duration(milliseconds: 300));
      await pumpIo(tester, () async {
        await Hive.box<Run>('sessions').flush();
      });
      expect(h.controller.sessionActive.value, isFalse);
      final saved = h.labeling.getRunById(id)!;
      expect(saved.tags, ['Label Journey']);
      expect(saved.endTime, isNotNull);
      expect(
        saved.labeledPoints.map((p) => p.location.latitude),
        containsAll([0.011, 0.031]),
      );
      expect(
        saved.labeledPoints.any((p) => p.location.latitude == 0.021),
        isFalse,
      );
      expect(
        saved.labeledPoints
            .where((p) => [0.011, 0.031].contains(p.location.latitude))
            .map((p) => p.label),
        everyElement(RoadLabel.good),
      );
      // Hive's existing DateTime adapter stores whole milliseconds. Keep the
      // ID and all other fields exact; only these top-level times need rounding
      // down because nested point/event copies are already millisecond-aligned.
      final expected = normalizeWireDates(saved.toJson()) as Map;
      expected['startTime'] =
          saved.startTime
              .subtract(Duration(microseconds: saved.startTime.microsecond))
              .toUtc()
              .toIso8601String();
      expected['endTime'] =
          saved.endTime!
              .subtract(Duration(microseconds: saved.endTime!.microsecond))
              .toUtc()
              .toIso8601String();
      await h.tab(tester, 'History');
      await tester.tap(find.text('Labeling sessions'));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(
        find.text(
          DateFormat(
            'EEE, dd.MM.yyyy HH:mm:ss',
            'en_US',
          ).format(saved.startTime),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpIo(tester, () async {
        await h.store.reopenRecords();
        final records = Hive.box<Run>('sessions').values;
        expect(records.map((r) => r.id), [id]);
        expect(normalizeWireDates(records.single.toJson()), expected);
        expect(
          jsonEncode(Hive.box<Run>('runs').values.single.toJson()),
          before,
        );
      });
    },
  );
}
