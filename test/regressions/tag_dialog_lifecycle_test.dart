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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/widgets/add_tags_dialog.dart';

import '../support/ui_harness.dart';

void main() {
  for (final kind in ['Run', 'Session']) {
    testWidgets('$kind keeps tags while saving and after a failed write', (
      tester,
    ) async {
      await configureView(tester);
      late BuildContext host;
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                host = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      final firstWrite = Completer<void>();
      final retryWrite = Completer<void>();
      final attempts = <List<String>>[];
      final result = showAddTagsDialog(
        host,
        kind,
        onSave: (tags) {
          attempts.add(tags);
          return attempts.length == 1 ? firstWrite.future : retryWrite.future;
        },
      );
      await tester.pumpAndSettle();
      final save = find.text('Save ${kind.toLowerCase()}');
      await tester.enterText(find.byType(TextField), 'riverside');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Saving…'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(attempts, [
        ['Riverside'],
      ]);

      firstWrite.completeError(StateError('Synthetic write failed'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not save the ${kind.toLowerCase()}. Please try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Riverside'), findsOneWidget);

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(attempts, [
        ['Riverside'],
        ['Riverside'],
      ]);
      retryWrite.complete();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(await result, ['Riverside']);
      expect(tester.takeException(), isNull);
    });

    for (final exit in ['save', 'caller removed', 'dismiss', 'root removed']) {
      testWidgets('tag dialog $kind lifetime after $exit', (tester) async {
        await configureView(tester);
        final visible = ValueNotifier(true);
        late BuildContext caller;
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
          final result = showAddTagsDialog(caller, kind, onSave: (_) async {});
          await tester.pumpAndSettle();
          final controller =
              tester.widget<TextField>(find.byType(TextField)).controller!;
          void probe() {}

          if (exit == 'root removed') {
            await tester.pumpWidget(const SizedBox.shrink());
          } else {
            if (exit == 'caller removed') {
              visible.value = false;
              await tester.pump();
              expect(caller.mounted, isFalse);
              expect(find.byType(AlertDialog), findsOneWidget);
            }
            if (exit == 'dismiss') {
              await tester.tapAt(const Offset(5, 5));
              await tester.pumpAndSettle();
              expect(find.byType(AlertDialog), findsOneWidget);
              final navigator = Navigator.of(
                tester.element(find.byType(AlertDialog)),
              );
              await navigator.maybePop();
              await tester.pumpAndSettle();
              expect(find.byType(AlertDialog), findsOneWidget);
              navigator.pop();
            } else {
              for (final text in ['zeta', ' alpha ', 'alpha']) {
                await tester.enterText(find.byType(TextField), text);
                await tester.testTextInput.receiveAction(TextInputAction.done);
                await tester.pump();
                expect(tester.takeException(), isNull);
              }
              expect(find.text('Alpha'), findsOneWidget);
              expect(find.text('Zeta'), findsOneWidget);
              await tester.tap(find.text('Save ${kind.toLowerCase()}'));
            }
            await tester.pump();
            controller.addListener(probe);
            controller.removeListener(probe);
            await tester.pumpAndSettle();
            expect(
              await result,
              exit == 'dismiss' ? isNull : ['Alpha', 'Zeta'],
            );
          }
          expect(() => controller.addListener(probe), throwsFlutterError);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          visible.dispose();
        }
      });
    }
  }
}
