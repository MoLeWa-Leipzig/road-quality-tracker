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
import 'package:permission_handler/permission_handler.dart';
import 'package:road_quality_tracker/services/apk_installer.dart';

import 'ui_harness.dart';
export 'ui_harness.dart';

class ControlledApkPlatform implements ApkInstallPlatform {
  final status = Completer<bool>();
  final request = Completer<PermissionStatus>();
  final package = Completer<String>();
  final calls = <String>[];

  @override
  bool get isAndroid => true;

  @override
  Future<bool> hasInstallPermission() {
    calls.add('status');
    return status.future;
  }

  @override
  Future<PermissionStatus> requestInstallPermission() {
    calls.add('request');
    return request.future;
  }

  @override
  Future<String> packageName() {
    calls.add('package');
    return package.future;
  }

  @override
  void openFile(String path) => calls.add('open:$path');

  @override
  VoidCallback settingsAction(String packageName) {
    calls.add('settings:$packageName');
    return () => calls.add('launch:$packageName');
  }
}

class ApkInstallerHarness {
  final platform = ControlledApkPlatform();
  final visible = ValueNotifier(true);
  late BuildContext caller;

  Future<void> open(WidgetTester tester) async {
    await configureView(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      if (!platform.status.isCompleted) {
        platform.status.complete(false);
      }
      if (!platform.request.isCompleted) {
        platform.request.complete(PermissionStatus.denied);
      }
      if (!platform.package.isCompleted) {
        platform.package.complete('updates.invalid');
      }
      await tester.pump();
      visible.dispose();
    });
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
                            body: Text('Synthetic install caller'),
                          );
                        },
                      )
                      : const Scaffold(body: Text('Replacement page')),
        ),
      ),
    );
  }

  Future<void> install() => ApkInstaller(
    platform: platform,
  ).install(context: caller, localFilePath: 'synthetic-update.apk');

  Future<void> remove(WidgetTester tester) async {
    visible.value = false;
    await tester.pump();
    expect(caller.mounted, isFalse);
  }

  Future<void> denyPermission(WidgetTester tester) async {
    platform.status.complete(false);
    await tester.pump();
    expect(platform.calls, ['status', 'request']);
    platform.request.complete(PermissionStatus.denied);
    await tester.pump();
    expect(platform.calls, ['status', 'request', 'package']);
  }
}
