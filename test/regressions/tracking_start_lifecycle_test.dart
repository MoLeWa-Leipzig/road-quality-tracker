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
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/pages/tracking_page.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import '../support/workflow_harness.dart';

void main() {
  for (final confirm in [false, true]) {
    testWidgets(
      'removed tracking caller ignores vehicle ${confirm ? "confirmation" : "cancellation"}',
      (tester) async {
        final h = WorkflowHarness();
        await h.open(tester);
        final context = tester.element(find.byType(TrackingPage));
        final route = ModalRoute.of(context)!;
        final navigator = Navigator.of(context);
        await tester.tap(find.text('Start run'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.text('Bike'));
        await tester.pump();
        navigator.replace(
          oldRoute: route,
          newRoute: MaterialPageRoute<dynamic>(
            builder: (_) => const Scaffold(body: Text('Replacement page')),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(TrackingPage), findsNothing);
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text(confirm ? 'Start run' : 'Cancel'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await pumpIo(tester, () => Hive.box<Run>('runs').flush());
        expect(h.service.commands, isEmpty);
        expect(RunTracker.runIsActive.value, isFalse);
        expect(Hive.box<Run>('runs').values, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
