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

import '../support/settings_load_harness.dart';

void main() {
  for (final removePage in [false, true]) {
    testWidgets(
      'settings update result frame ${removePage ? "after removal" : "while mounted"}',
      (tester) async {
        // The pinned host has no Android update transport; its ordinary result is false.
        expect(AppUpdater.updateSupported, isFalse);
        final host = SettingsLoadHarness('read:password');
        await host.open(tester);
        await host.complete(tester);
        final button = find.text('Check for app updates');
        await tester.ensureVisible(button);
        await tester.tap(button);
        if (removePage) await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text("You're already on the latest version."),
          removePage ? findsNothing : findsOneWidget,
        );
      },
    );
  }
}
