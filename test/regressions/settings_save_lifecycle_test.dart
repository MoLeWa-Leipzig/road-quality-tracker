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
  for (final heldKey in ['serverUrl', 'sendDeviceInfo']) {
    for (final scenario in ['unchanged', 'edited', 'removed']) {
      testWidgets('settings save held at $heldKey with $scenario page', (
        tester,
      ) async {
        final host = SettingsLoadHarness('write:$heldKey');
        await host.open(tester, expectPending: false);

        Future<void> edit(String prefix, bool share) async {
          for (final entry
              in {
                'Server URL': 'https://$prefix.invalid/api/',
                'Username': '$prefix-user',
                'Password': '$prefix-password',
              }.entries) {
            final field = find.widgetWithText(TextFormField, entry.key);
            await tester.ensureVisible(field);
            await tester.enterText(field, entry.value);
          }
          for (final text in ['Share device hash', 'Share device info']) {
            final tile = find.widgetWithText(SwitchListTile, text);
            if (tester.widget<SwitchListTile>(tile).value != share) {
              await tester.ensureVisible(tile);
              await tester.tap(tile);
              await tester.pump();
            }
          }
        }

        await edit('clicked', false);
        await tester.ensureVisible(find.text('Save settings'));
        await tester.tap(find.text('Save settings'));
        await tester.pump();
        expect(host.calls, contains(host.heldOperation));
        if (scenario == 'edited') await edit('later', true);
        if (scenario == 'removed') {
          await tester.pumpWidget(const SizedBox.shrink());
        }
        await host.complete(tester);
        expect(tester.takeException(), isNull);
        expect(
          {
            for (final key in [
              'serverUrl',
              'username',
              'password',
              'trackingUrl',
              'labelingUrl',
              'sendDeviceHash',
              'sendDeviceInfo',
            ])
              key: host.values[key],
          },
          {
            'serverUrl': 'https://clicked.invalid/api/',
            'username': 'clicked-user',
            'password': 'clicked-password',
            'trackingUrl': 'https://clicked.invalid/api/upload',
            'labelingUrl': 'https://clicked.invalid/api/upload-labels',
            'sendDeviceHash': 'false',
            'sendDeviceInfo': 'false',
          },
        );
        expect(host.calls.where((call) => call.startsWith('write:')).toList(), [
          'write:serverUrl',
          'write:username',
          'write:password',
          'write:trackingUrl',
          'write:labelingUrl',
          'write:sendDeviceHash',
          'write:sendDeviceInfo',
        ]);
        if (scenario != 'removed') {
          final button = tester.widget<ElevatedButton>(
            find.ancestor(
              of: find.text('Save settings'),
              matching: find.byWidgetPredicate(
                (widget) => widget is ElevatedButton,
              ),
            ),
          );
          expect(
            button.style!.elevation!.resolve({}),
            scenario == 'edited' ? 3 : 0,
          );
          expect(
            find.text(scenario == 'edited' ? 'later-user' : 'clicked-user'),
            findsOneWidget,
          );
        }
      });
    }
  }
}
