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

import '../support/apk_installer_harness.dart';

void main() {
  for (final removed in [false, true]) {
    for (final action in ['Cancel', 'Go to settings']) {
      testWidgets(
        'installer settings $action with ${removed ? "removed" : "mounted"} caller',
        (tester) async {
          final host = ApkInstallerHarness();
          await host.open(tester);
          final result = host.install();
          await host.denyPermission(tester);
          host.platform.package.complete('updates.invalid');
          await result;
          await tester.pumpAndSettle();
          expect(find.text('Permission required'), findsOneWidget);
          expect(host.platform.calls, [
            'status',
            'request',
            'package',
            'settings:updates.invalid',
          ]);
          if (removed) await host.remove(tester);
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          expect(host.platform.calls, [
            'status',
            'request',
            'package',
            'settings:updates.invalid',
            if (action == 'Go to settings') 'launch:updates.invalid',
          ]);
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'installer package reply after removal creates no settings action',
    (tester) async {
      final host = ApkInstallerHarness();
      await host.open(tester);
      final result = host.install();
      await host.denyPermission(tester);
      await host.remove(tester);
      host.platform.package.complete('updates.invalid');
      await result;
      await tester.pumpAndSettle();
      expect(host.platform.calls, ['status', 'request', 'package']);
      expect(find.text('Permission required'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('installer removed before settings frame shows no prompt', (
    tester,
  ) async {
    final host = ApkInstallerHarness();
    await host.open(tester);
    final result = host.install();
    await host.denyPermission(tester);
    host.platform.package.complete('updates.invalid');
    await result;
    await host.remove(tester);
    await tester.pumpAndSettle();
    expect(host.platform.calls, [
      'status',
      'request',
      'package',
      'settings:updates.invalid',
    ]);
    expect(find.text('Permission required'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
