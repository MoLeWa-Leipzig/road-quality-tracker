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

import 'dart:ui' show SemanticsAction, SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/main.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import 'support/ui_harness.dart';

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  timedWidgetTest('App renders smoke test', (tester) async {
    await configureView(tester);
    final tracking = TrackingHistoryProvider();
    final labeling = LabelingHistoryProvider();
    final logger = QuietLogger();
    final controller = LabelingController();
    addTearDown(tracking.dispose);
    addTearDown(labeling.dispose);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: tracking),
          ChangeNotifierProvider.value(value: labeling),
        ],
        child: RoadQualityTrackerApp(
          backgroundService: UnusedBackgroundService(),
          runLogger: logger,
          runTracker: RunTracker.create(logger),
          labelingController: controller,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Road Quality Tracker'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(
      find.textContaining('Location services are needed for recording runs.'),
      findsOneWidget,
    );
    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(find.bySemanticsLabel('Ask for permissions'), findsOneWidget);
      final action =
          tester
              .getSemantics(find.bySemanticsLabel('Ask for permissions'))
              .getSemanticsData();
      expect(action.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(action.hasFlag(SemanticsFlag.isEnabled), isTrue);
      expect(action.hasAction(SemanticsAction.tap), isTrue);
      await expectCoreAccessibility(tester);
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
