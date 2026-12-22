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
import 'package:road_quality_tracker/pages/settings_page.dart';

import 'ui_harness.dart';

class SettingsLoadHarness {
  final String heldOperation;
  final String? failedOperation;
  final reply = Completer<void>();
  final calls = <String>[];
  final values = <String, String>{
    'serverUrl': 'https://settings.invalid/api',
    'username': 'synthetic-user',
    'password': 'synthetic-password',
    'deviceHash': 'synthetic-device',
    'deviceHashVersion2': 'true',
    'sendDeviceHash': 'true',
    'sendDeviceInfo': 'true',
  };

  SettingsLoadHarness(this.heldOperation, {this.failedOperation}) {
    if (heldOperation == 'write:deviceHashVersion2') {
      values['deviceHashVersion2'] = 'false';
    }
  }

  Future<void> open(
    WidgetTester tester, {
    bool expectPending = true,
    Size? viewport,
    double textScale = 1,
  }) async {
    await configureView(tester);
    if (viewport != null) tester.view.physicalSize = viewport;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const storage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    const package = MethodChannel('dev.fluttercommunity.plus/package_info');
    messenger.setMockMethodCallHandler(storage, (call) async {
      final args = call.arguments as Map;
      final key = args['key'] as String;
      final operation = '${call.method}:$key';
      calls.add(operation);
      if (operation == heldOperation) await reply.future;
      if (operation == failedOperation) {
        throw PlatformException(code: 'synthetic-storage-failure');
      }
      switch (call.method) {
        case 'read':
          return values[key];
        case 'write':
          values[key] = args['value'] as String;
          return null;
        default:
          throw StateError(
            'Unexpected settings storage operation: ${call.method}',
          );
      }
    });
    messenger.setMockMethodCallHandler(package, (call) async {
      expect(call.method, 'getAll');
      calls.add('package');
      if (heldOperation == 'package') await reply.future;
      return {
        'appName': 'Synthetic app',
        'packageName': 'settings.invalid',
        'version': '1.0.0',
        'buildNumber': '11',
        'buildSignature': '',
      };
    });
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      if (!reply.isCompleted) reply.complete();
      await tester.pump();
      messenger.setMockMethodCallHandler(storage, null);
      messenger.setMockMethodCallHandler(package, null);
    });
    await tester.pumpWidget(
      testApp(SettingsPage(logger: QuietLogger()), textScale: textScale),
    );
    await tester.pumpAndSettle();
    if (expectPending) expect(calls, contains(heldOperation));
  }

  Future<void> complete(WidgetTester tester) async {
    reply.complete();
    await tester.pumpAndSettle();
  }
}
