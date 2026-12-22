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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/pages/labeling_page.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import 'workflow_harness.dart';

class LabelingServiceFixture extends WorkflowService {
  int starts = 0;
  int stops = 0;

  @override
  void invoke(String method, [Map<String, dynamic>? arg]) {
    super.invoke(method, arg);
    if (method == 'startAsForeground') starts++;
    if (method == 'stopForeground') stops++;
  }
}

class LabelingHarness {
  final store = TestHiveStore();
  final controller = LabelingController();
  final service = LabelingServiceFixture();
  final visible = ValueNotifier(true);
  late LabelingHistoryProvider history;

  Future<void> open(WidgetTester tester) async {
    await configureView(tester);
    final inputs = WorkflowInputs()..install();
    await tester.runAsync(store.open);
    history = LabelingHistoryProvider();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpIo(tester, () async {
        if (controller.runIsActive) await controller.endRun();
        await Hive.box<Run>('sessions').flush();
        await controller.dispose();
      });
      history.dispose();
      visible.dispose();
      await tester.runAsync(store.close);
    });
    await tester.pumpWidget(
      testApp(
        ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder:
              (_, shown, __) =>
                  shown
                      ? ChangeNotifierProvider<LabelingHistoryProvider>.value(
                        value: history,
                        child: LabelingPage(
                          labelingController: controller,
                          backgroundService: service,
                        ),
                      )
                      : const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();
    await inputs.sample(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(controller.isReady.value, isTrue);
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.text('Start labeling'));
    await tester.pumpAndSettle();
    expect(find.text('Select labeling settings'), findsOneWidget);
  }

  Future<void> confirmSettings(
    WidgetTester tester, {
    bool finishDelay = true,
  }) async {
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    if (!finishDelay) return;
    await tester.pump(const Duration(milliseconds: 350));
    await pumpIo(tester, () => Hive.box<Run>('sessions').flush());
    await tester.pump();
  }

  Future<void> removePage(WidgetTester tester) async {
    visible.value = false;
    await tester.pump();
    expect(find.byType(LabelingPage), findsNothing);
    expect(find.byType(AlertDialog), findsOneWidget);
  }
}
