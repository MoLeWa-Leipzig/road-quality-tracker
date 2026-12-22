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

import '../support/update_dialog_harness.dart';

void main() {
  for (final scenario in [
    'cancel',
    'download',
    'caller removed',
    'removed before frame',
    'stale entry',
  ]) {
    testWidgets('update prompt lifetime: $scenario', (tester) async {
      final host = UpdateDialogHarness();
      await host.open(tester);
      if (scenario == 'stale entry') {
        await host.removeCaller(tester);
        await host.show();
      } else {
        final result = host.show();
        await tester.pumpAndSettle();
        expect(find.text('Update available!'), findsOneWidget);
        if (scenario == 'caller removed') await host.removeCaller(tester);
        await tester.tap(
          find.text(scenario == 'cancel' ? 'Not now' : 'Download'),
        );
        if (scenario == 'removed before frame') {
          await host.removeCaller(tester);
        } else {
          await tester.pump();
        }
        await result;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        if (scenario == 'download') {
          expect(find.text('App update'), findsOneWidget);
          expect(host.client.downloads, 1);
          host.client.finish();
          await tester.pumpAndSettle();
          expect(
            find.text('Download failed. Please try again.'),
            findsOneWidget,
          );
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
        }
      }
      expect(host.client.downloads, scenario == 'download' ? 1 : 0);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
