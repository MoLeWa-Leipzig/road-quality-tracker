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
import 'package:road_quality_tracker/widgets/install_permission_dialog.dart';

import '../support/ui_harness.dart';

void main() {
  for (final removed in [false, true]) {
    for (final action in ['Cancel', 'Go to settings']) {
      testWidgets(
        'install permission $action with ${removed ? "removed" : "mounted"} caller',
        (tester) async {
          await configureView(tester);
          final visible = ValueNotifier(true);
          late BuildContext caller;
          var launches = 0;
          try {
            await tester.pumpWidget(
              testApp(
                ValueListenableBuilder<bool>(
                  valueListenable: visible,
                  builder:
                      (_, shown, __) =>
                          shown
                              ? Builder(
                                builder: (context) {
                                  caller = context;
                                  return const Scaffold(
                                    body: Text('Synthetic caller'),
                                  );
                                },
                              )
                              : const Scaffold(body: Text('Replacement page')),
                ),
              ),
            );
            final result = showDialog<void>(
              context: caller,
              builder:
                  (_) =>
                      InstallPermissionDialog(onOpenSettings: () => launches++),
            );
            await tester.pumpAndSettle();
            expect(find.text('Permission required'), findsOneWidget);
            if (removed) {
              visible.value = false;
              await tester.pump();
              expect(caller.mounted, isFalse);
            }
            await tester.tap(find.text(action));
            await tester.pumpAndSettle();
            await result;
            expect(find.byType(AlertDialog), findsNothing);
            expect(launches, action == 'Go to settings' ? 1 : 0);
            expect(tester.takeException(), isNull);
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            visible.dispose();
          }
        },
      );
    }
  }
}
