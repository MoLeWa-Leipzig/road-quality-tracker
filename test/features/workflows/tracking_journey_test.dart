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
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../../support/fixtures.dart';
import '../../support/workflow_harness.dart';

void main() {
  timedWidgetTest('tracking navigation save journey persists the correct run', (
    tester,
  ) async {
    final h = WorkflowHarness();
    await h.open(tester);
    final other = trackingFixture(id: 'other-run', name: 'Other ride');
    final otherBefore = jsonEncode(other.toJson());
    await pumpIo(tester, () async {
      h.tracking.addRun(other);
      await Hive.box<Run>('runs').flush();
    });
    await tester.tap(find.text('Start run'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(Hive.box<Run>('runs').length, 1);
    await h.startTracking(tester);
    final id = h.tracker.activeRun!.id;
    await h.inputs.sample(tester, latitude: 0.003, longitude: 0.004);
    expect(h.tracker.activeRun!.runPoints, isNotEmpty);
    await h.tab(tester, 'History');
    expect(RunTracker.runIsActive.value, isTrue);
    await h.tab(tester, 'Tracking');
    expect(find.text('End run'), findsOneWidget);
    await tester.tap(find.text('End run'));
    await pumpIo(tester, () async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pump(const Duration(milliseconds: 300));
    await waitForUi(tester, find.text('Save run'));
    await tester.enterText(find.byType(TextField), 'journey');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.text('Save run'));
    await tester.pump(const Duration(milliseconds: 300));
    await pumpIo(tester, () async {
      await Hive.box<Run>('runs').flush();
    });
    expect(RunTracker.runIsActive.value, isFalse);
    final saved = h.tracking.getRunById(id)!;
    expect(saved.vehicleType, 'Bike');
    expect(saved.tags, ['Journey']);
    expect(saved.endTime, isNotNull);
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
    expect(
      find.text(
        DateFormat('EEE, dd.MM.yyyy HH:mm:ss', 'en_US').format(saved.startTime),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpIo(tester, () async {
      await h.store.reopenRecords();
      final records = Hive.box<Run>('runs').values;
      expect(records.map((r) => r.id), unorderedEquals([id, other.id]));
      expect(
        normalizeWireDates(records.singleWhere((r) => r.id == id).toJson()),
        expected,
      );
      expect(
        jsonEncode(records.singleWhere((r) => r.id == other.id).toJson()),
        otherBefore,
      );
    });
  });
}
