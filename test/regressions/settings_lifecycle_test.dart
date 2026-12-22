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

List<TextEditingController> _connectionControllers(WidgetTester tester) {
  final result = [
    for (final label in ['Server URL', 'Username', 'Password'])
      tester
          .widget<TextFormField>(find.widgetWithText(TextFormField, label))
          .controller!,
  ];
  void probe() {}
  for (final controller in result) {
    controller.addListener(probe);
    controller.removeListener(probe);
  }
  return result;
}

void _expectDisposed(List<TextEditingController> values) {
  void probe() {}
  for (final controller in values) {
    expect(() => controller.addListener(probe), throwsFlutterError);
  }
}

void main() {
  testWidgets('settings controllers belong to each page visit', (tester) async {
    List<TextEditingController>? previous;
    for (var visit = 0; visit < 2; visit++) {
      final host = SettingsLoadHarness('read:password');
      await host.open(tester);
      await host.complete(tester);
      final fields = _connectionControllers(tester);
      expect(fields.map((field) => field.text).toList(), [
        host.values['serverUrl'],
        host.values['username'],
        host.values['password'],
      ]);
      if (previous != null) {
        for (var index = 0; index < fields.length; index++) {
          expect(fields[index], isNot(same(previous[index])));
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
      _expectDisposed(fields);
      previous = fields;
      expect(tester.takeException(), isNull);
    }
  });

  for (final key in ['serverUrl', 'username', 'password']) {
    testWidgets('settings controllers dispose during pending $key load', (
      tester,
    ) async {
      final host = SettingsLoadHarness('read:$key');
      await host.open(tester);
      final fields = _connectionControllers(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      _expectDisposed(fields);
      await host.complete(tester);
      expect(tester.takeException(), isNull);
      expect(host.calls.where((call) => call.startsWith('write:')), isEmpty);
    });
  }

  for (final key in ['serverUrl', 'sendDeviceInfo']) {
    testWidgets('settings controllers dispose during pending $key save', (
      tester,
    ) async {
      final host = SettingsLoadHarness('write:$key');
      await host.open(tester, expectPending: false);
      final fields = _connectionControllers(tester);
      final username = find.widgetWithText(TextFormField, 'Username');
      await tester.ensureVisible(username);
      await tester.enterText(username, 'pending-user');
      await tester.ensureVisible(find.text('Save settings'));
      await tester.tap(find.text('Save settings'));
      await tester.pump();
      expect(host.calls, contains(host.heldOperation));
      await tester.pumpWidget(const SizedBox.shrink());
      _expectDisposed(fields);
      await host.complete(tester);
      expect(tester.takeException(), isNull);
      expect(host.values['username'], 'pending-user');
      expect(
        host.calls.where((call) => call.startsWith('write:')),
        hasLength(7),
      );
      expect(host.calls.last, 'write:sendDeviceInfo');
    });
  }

  for (final operation in [
    'read:password',
    'read:sendDeviceInfo',
    'read:deviceHashVersion2',
    'write:deviceHashVersion2',
  ]) {
    for (final removePage in [false, true]) {
      testWidgets(
        'settings $operation completes ${removePage ? "after removal" : "while mounted"}',
        (tester) async {
          final host = SettingsLoadHarness(operation);
          await host.open(tester);
          final controllers = _connectionControllers(tester);
          final before =
              controllers.map((controller) => controller.text).toList();
          if (removePage) await tester.pumpWidget(const SizedBox.shrink());
          await host.complete(tester);
          expect(tester.takeException(), isNull);
          expect(
            controllers.map((controller) => controller.text).toList(),
            removePage
                ? before
                : [
                  host.values['serverUrl'],
                  host.values['username'],
                  host.values['password'],
                ],
          );
          if (!removePage) {
            for (final text in ['Share device hash', 'Share device info']) {
              expect(
                tester
                    .widget<SwitchListTile>(
                      find.widgetWithText(SwitchListTile, text),
                    )
                    .value,
                isTrue,
              );
            }
            expect(find.textContaining('Hash suffix:'), findsOneWidget);
          }
          if (operation == 'write:deviceHashVersion2') {
            expect(host.values['deviceHashVersion2'], 'true');
            expect(
              host.calls.where((call) => call.startsWith('write:')).toList(),
              ['write:deviceHash', 'write:deviceHashVersion2'],
            );
          }
        },
      );
    }
  }
}
