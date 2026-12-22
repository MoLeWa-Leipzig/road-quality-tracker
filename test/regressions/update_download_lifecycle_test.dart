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
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/update_dialog_harness.dart';

void main() {
  for (final phase in ['headers', 'path']) {
    for (final exit in ['mounted', 'cancel', 'back', 'root removed']) {
      testWidgets('update download $phase reply with $exit dialog', (
        tester,
      ) async {
        final host = UpdateDialogHarness();
        await host.open(tester);
        final pathReply = Completer<String?>();
        var pathRequests = 0;
        const channel = MethodChannel('plugins.flutter.io/path_provider');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'getTemporaryDirectory');
          pathRequests++;
          return pathReply.future;
        });
        addTearDown(() async {
          if (!pathReply.isCompleted) pathReply.complete(null);
          await tester.pump();
          messenger.setMockMethodCallHandler(channel, null);
        });
        final prompt = host.show();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Download'));
        await tester.pump();
        await prompt;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(host.client.downloads, 1);
        expect(find.text('App update'), findsOneWidget);
        if (phase == 'path') {
          host.client.finish(status: 200);
          await tester.pump();
          expect(pathRequests, 1);
        }
        if (exit == 'cancel') {
          await tester.tap(find.text('Cancel'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.text('App update'), findsNothing);
        } else if (exit == 'back') {
          await tester.binding.handlePopRoute();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.text('App update'), findsNothing);
        } else if (exit == 'root removed') {
          await tester.pumpWidget(const SizedBox.shrink());
        }
        await tester.pump();
        expect(host.client.closes, exit == 'mounted' ? isEmpty : [true]);
        if (phase == 'headers') {
          host.client.finish();
        } else {
          // No local directory is returned and no package file is opened.
          pathReply.complete(null);
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(host.client.closes, [true]);
        expect(
          find.text('Download failed. Please try again.'),
          exit == 'mounted' ? findsOneWidget : findsNothing,
        );
        expect(pathRequests, phase == 'path' ? 1 : 0);
        if (exit == 'mounted') {
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        }
      });
    }
  }
}
