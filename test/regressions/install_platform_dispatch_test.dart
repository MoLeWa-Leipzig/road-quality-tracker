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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/version_update.dart';

import '../support/ui_harness.dart';

void main() {
  for (final removed in [false, true]) {
    testWidgets(
      'installer unsupported host with ${removed ? "removed" : "mounted"} caller',
      (tester) async {
        expect(Platform.isAndroid, isFalse);
        await configureView(tester);
        var permissionCalls = 0;
        const channel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          permissionCalls++;
          throw StateError(
            'Unexpected permission dispatch on unsupported host',
          );
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        late BuildContext caller;
        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) {
                caller = context;
                return const Scaffold(body: Text('Synthetic install caller'));
              },
            ),
          ),
        );
        if (removed) await tester.pumpWidget(const SizedBox.shrink());
        await AppUpdater.handleApkInstall(
          context: caller,
          localFilePath: 'synthetic-update.apk',
        );
        expect(permissionCalls, 0);
        expect(find.text('Permission required'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
