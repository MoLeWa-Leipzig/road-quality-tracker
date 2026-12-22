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
import 'package:road_quality_tracker/services/version_update.dart';

import '../support/permission_startup_harness.dart';

void main() {
  setUp(() {
    AppUpdater.currentBuild = 11;
    AppUpdater.latestBuild = 12;
    AppUpdater.downloadSize = 1000000;
    AppUpdater.updateDate = DateTime.utc(2026, 1, 15, 12);
    AppUpdater.updateUrl = 'https://updates.invalid/update.apk';
  });
  for (final available in <bool?>[true, false, null]) {
    for (final removed in [false, true]) {
      testWidgets(
        'startup update $available with ${removed ? "removed" : "mounted"} gate',
        (tester) async {
          final host = PermissionStartupHarness();
          await host.open(tester);
          final settings = StartupSettings(true);
          host.startup.settings.complete(settings);
          await tester.pump();
          expect(settings.reads, 1);
          expect(host.startup.updateChecks, 1);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          if (removed) await host.remove(tester);
          host.startup.update.complete(available);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(
            find.byType(BottomNavigationBar),
            removed ? findsNothing : findsOneWidget,
          );
          expect(
            find.text('Update available!'),
            !removed && available == true ? findsOneWidget : findsNothing,
          );
          if (!removed && available == true) {
            await tester.tap(find.text('Not now'));
            await tester.pumpAndSettle();
            expect(find.text('Update available!'), findsNothing);
            expect(find.text('App update'), findsNothing);
          }
          expect(host.startup.updateChecks, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('startup update frame after removal shows no prompt', (
    tester,
  ) async {
    final host = PermissionStartupHarness();
    await host.open(tester);
    host.startup.settings.complete(StartupSettings(true));
    await tester.pump();
    expect(host.startup.updateChecks, 1);
    host.startup.update.complete(true);
    await tester.idle();
    await host.remove(tester);
    await tester.pump();
    expect(find.text('Update available!'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
