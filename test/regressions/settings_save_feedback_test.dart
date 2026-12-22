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

import '../support/settings_load_harness.dart';

void main() {
  testWidgets('settings can be saved with large text and the keyboard open', (
    tester,
  ) async {
    final host = SettingsLoadHarness('write:serverUrl');
    await host.open(
      tester,
      expectPending: false,
      viewport: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    final username = find.widgetWithText(TextFormField, 'Username');
    await tester.ensureVisible(username);
    await tester.enterText(username, 'updated-user');
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final save = find.text('Save settings');
    await tester.scrollUntilVisible(
      save,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    await tester.tap(save);
    await tester.pump();
    expect(host.calls, contains('write:serverUrl'));
    await host.complete(tester);
    expect(host.values['username'], 'updated-user');
    expect(tester.takeException(), isNull);
  });

  for (final key in ['serverUrl', 'sendDeviceInfo']) {
    for (final fail in [false, true]) {
      for (final removePage in [false, true]) {
        testWidgets(
          'settings save $key ${fail ? "failure" : "success"} ${removePage ? "after removal" : "while mounted"}',
          (tester) async {
            final operation = 'write:$key';
            final host = SettingsLoadHarness(
              operation,
              failedOperation: fail ? operation : null,
            );
            await host.open(tester, expectPending: false);
            final username = find.widgetWithText(TextFormField, 'Username');
            await tester.ensureVisible(username);
            await tester.enterText(username, 'feedback-user');
            await tester.pump();
            await tester.ensureVisible(find.text('Save settings'));
            await tester.tap(find.text('Save settings'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            expect(host.calls, contains(operation));
            final prematureSuccess =
                find.text('Saved changes.').evaluate().isNotEmpty;
            expect(
              find.text('Could not save all settings. Please try again.'),
              findsNothing,
            );
            if (removePage) await tester.pumpWidget(const SizedBox.shrink());
            await host.complete(tester);
            expect(tester.takeException(), isNull);
            expect(prematureSuccess, isFalse);
            expect(
              find.text('Saved changes.'),
              !fail && !removePage ? findsOneWidget : findsNothing,
            );
            expect(
              find.text('Could not save all settings. Please try again.'),
              fail && !removePage ? findsOneWidget : findsNothing,
            );
            final writes =
                host.calls.where((call) => call.startsWith('write:')).toList();
            expect(writes, hasLength(fail && key == 'serverUrl' ? 1 : 7));
            expect(
              host.values['username'],
              fail && key == 'serverUrl' ? 'synthetic-user' : 'feedback-user',
            );
            if (!removePage) {
              final button = tester.widget<ElevatedButton>(
                find.ancestor(
                  of: find.text('Save settings'),
                  matching: find.byWidgetPredicate(
                    (widget) => widget is ElevatedButton,
                  ),
                ),
              );
              expect(button.style!.elevation!.resolve({}), fail ? 3 : 0);
            }
          },
        );
      }
    }
  }
}
