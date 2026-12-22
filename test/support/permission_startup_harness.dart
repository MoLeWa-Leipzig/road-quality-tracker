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
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/pages/permission_gate.dart';
import 'package:road_quality_tracker/services/permission_startup.dart';

import 'workflow_harness.dart';
export 'workflow_harness.dart';

class StartupSettings implements Box<dynamic> {
  final bool? continueFlag;
  int reads = 0;

  StartupSettings(this.continueFlag);

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) {
    expect(key, equals('permission_continueAnyway2'));
    expect(defaultValue, false);
    reads++;
    return continueFlag ?? defaultValue;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError(
        'Unexpected startup storage operation: ${invocation.memberName}',
      );
}

class ControlledPermissionStartup implements PermissionStartup {
  final settings = Completer<Box<dynamic>>();
  final update = Completer<bool?>();
  int opens = 0;
  int updateChecks = 0;

  @override
  Future<Box<dynamic>> openSettings() {
    opens++;
    return settings.future;
  }

  @override
  Future<bool?> updateAvailable() {
    updateChecks++;
    return update.future;
  }
}

class PermissionStartupHarness {
  final workflow = WorkflowHarness();
  final startup = ControlledPermissionStartup();

  Future<void> open(WidgetTester tester) async {
    await workflow.open(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      if (!startup.settings.isCompleted) {
        startup.settings.complete(StartupSettings(false));
      }
      if (!startup.update.isCompleted) startup.update.complete(false);
      await tester.pump();
    });
    await tester.pumpWidget(
      testApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: workflow.tracking),
            ChangeNotifierProvider.value(value: workflow.labeling),
          ],
          child: PermissionGate(
            backgroundService: workflow.service,
            runLogger: workflow.logger,
            runTracker: workflow.tracker,
            labelingController: workflow.controller,
            startup: startup,
          ),
        ),
      ),
    );
    expect(startup.opens, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  }

  Future<void> remove(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    expect(find.byType(PermissionGate), findsNothing);
  }
}
