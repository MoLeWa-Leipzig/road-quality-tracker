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

import '../support/permission_startup_harness.dart';

void main() {
  for (final flag in <bool?>[null, false]) {
    testWidgets(
      'startup storage ${flag == null ? "missing" : "false"} while mounted',
      (tester) async {
        final host = PermissionStartupHarness();
        await host.open(tester);
        final settings = StartupSettings(flag);
        host.startup.settings.complete(settings);
        await tester.pump();
        expect(settings.reads, 1);
        expect(host.startup.updateChecks, 0);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Ask for permissions'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final flag in [false, true]) {
    testWidgets('startup storage $flag after removal', (tester) async {
      final host = PermissionStartupHarness();
      await host.open(tester);
      await host.remove(tester);
      final settings = StartupSettings(flag);
      host.startup.settings.complete(settings);
      await tester.pump();
      expect(settings.reads, 0);
      expect(host.startup.updateChecks, 0);
      expect(find.text('Ask for permissions'), findsNothing);
      expect(find.text('Update available!'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
