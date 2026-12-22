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
import 'package:road_quality_tracker/config/history_config.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/widgets/history_entry_card.dart';

void main() {
  for (final mode in HistoryMode.values) {
    testWidgets('${mode.name} history preserves custom titles', (tester) async {
      final start = DateTime(2026, 11, 11, 13, 20);
      final run =
          mode == HistoryMode.tracking
              ? Run.createTracking(start, 'Car')
              : Run.createLabeling(start);

      Future<void> expectTitle(String expected) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HistoryEntryCard(
                mode: mode,
                run: run,
                isSelecting: false,
                isRunning: false,
                actionButtons: const SizedBox.shrink(),
                selectionControls: const SizedBox.shrink(),
                onTap: () {},
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text(expected), findsOneWidget);
      }

      await expectTitle('Wed, 11.11.2026 13:20:00');
      for (final name in [
        'A, morning ride',
        'Morning ride, riverside',
        'Wednesday, riverside',
      ]) {
        run.name = name;
        await expectTitle(name);
      }
    });
  }
}
