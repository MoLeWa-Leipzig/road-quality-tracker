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
import 'package:road_quality_tracker/widgets/labeling_settings_dialog.dart';

void main() {
  testWidgets('rejects negative and non-finite settings and accepts zero', (
    tester,
  ) async {
    final initial = LabelingSettings(
      offsetMs: 350,
      eraseSeconds: 5,
      minDtMs: 200,
      minMoveM: 1,
    );
    LabelingSettings? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed: () async {
                    saved = await showDialog<LabelingSettings>(
                      context: context,
                      builder: (_) => LabelingSettingsDialog(initial: initial),
                    );
                  },
                  child: const Text('Open settings'),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    bool canConfirm() => tester.widget<FilledButton>(confirm).onPressed != null;
    expect(canConfirm(), isTrue);
    final fields = find.byType(TextField);
    for (var index = 0; index < 4; index++) {
      final field = fields.at(index);
      await tester.ensureVisible(field);
      final invalidValues = index == 3 ? ['-1', 'NaN', 'Infinity'] : ['-1'];
      for (final value in invalidValues) {
        await tester.enterText(field, value);
        await tester.pump();
        expect(canConfirm(), isFalse, reason: 'Field $index with $value');
      }
      await tester.enterText(field, '0');
      await tester.pump();
      expect(canConfirm(), isTrue);
    }

    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(saved?.offsetMs, 0);
    expect(saved?.eraseSeconds, 0);
    expect(saved?.minDtMs, 0);
    expect(saved?.minMoveM, 0);
  });
}
