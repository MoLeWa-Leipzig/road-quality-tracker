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
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/pages/settings_page.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../../support/fixtures.dart';
import '../../support/workflow_harness.dart';

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  timedWidgetTest(
    'settings save and reopen retain routes credentials and opt-outs',
    (tester) async {
      await configureView(tester);
      WorkflowInputs().install();
      FlutterSecureStorage.setMockInitialValues({
        'serverUrl': 'https://baseline.invalid/old',
        'username': 'old-dummy-user',
        'password': 'old-dummy-pass',
        'sendDeviceHash': 'true',
        'sendDeviceInfo': 'true',
        'deviceHash': 'synthetic-device',
        'deviceHashVersion2': 'true',
      });
      Future<void> open() async {
        await tester.pumpWidget(testApp(SettingsPage(logger: QuietLogger())));
        await tester.pumpAndSettle(
          const Duration(milliseconds: 50),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 2),
        );
      }

      Finder field(String label) => find.widgetWithText(TextFormField, label);
      await open();
      for (final entry
          in {
            'Server URL': 'https://baseline.invalid/api/',
            'Username': 'dummy-user',
            'Password': 'dummy-pass',
          }.entries) {
        await tester.ensureVisible(field(entry.key));
        await tester.enterText(field(entry.key), entry.value);
      }
      for (final text in ['Share device hash', 'Share device info']) {
        await tester.ensureVisible(find.text(text));
        await tester.tap(find.text(text));
        await tester.pump();
      }
      await tester.ensureVisible(find.text('Save settings'));
      await tester.tap(find.text('Save settings'));
      await tester.pump();
      const storage = FlutterSecureStorage();
      final saved = await storage.readAll();
      expect(saved['serverUrl'], 'https://baseline.invalid/api/');
      expect(saved['username'], 'dummy-user');
      expect(saved['password'], 'dummy-pass');
      expect(saved['trackingUrl'], 'https://baseline.invalid/api/upload');
      expect(
        saved['labelingUrl'],
        'https://baseline.invalid/api/upload-labels',
      );
      expect(saved['sendDeviceHash'], 'false');
      expect(saved['sendDeviceInfo'], 'false');
      await tester.pumpWidget(const SizedBox.shrink());
      await open();
      expect(find.text('https://baseline.invalid/api/'), findsOneWidget);
      expect(find.text('dummy-user'), findsOneWidget);
      final input = tester.widget<TextFormField>(field('Password'));
      expect(input.controller!.text, 'dummy-pass');
      for (final text in ['Share device hash', 'Share device info']) {
        expect(
          tester
              .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, text))
              .value,
          isFalse,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  timedWidgetTest(
    'log review cancel and delete retain the other named record',
    (tester) async {
      await configureView(tester);
      final history = TrackingHistoryProvider();
      addTearDown(history.dispose);
      final a = trackingFixture(id: 'log-run-a', name: 'Older ride');
      final b = trackingFixture(id: 'log-run-b', name: 'Newest ride');
      const legacyWarning =
          '[2000-01-01 – 12:00:00] - [WARNING] Synthetic warning B';
      await pumpIo(tester, () async {
        history.addRun(a);
        history.addRun(b);
        await Hive.box<Run>('runs').flush();
        final box = await Hive.openBox('runLoggerBugReports');
        await Hive.openBox('runLoggerCurrent');
        await box.addAll([
          RunLog(runId: a.id, startTime: fixtureTime)
            ..warnings = ['Synthetic warning A'],
          RunLog(
            runId: b.id,
            startTime: fixtureTime.add(const Duration(seconds: 1)),
          )..warnings = [legacyWarning],
        ]);
      });
      await tester.pumpWidget(
        testApp(
          ChangeNotifierProvider.value(value: history, child: const LogPage()),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Newest ride'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining(legacyWarning), findsOneWidget);
      const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
      final messenger = tester.binding.defaultBinaryMessenger;
      MethodCall? shareCall;
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        shareCall = call;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
      await tester.tap(find.text('Share'));
      await tester.pump();
      expect(shareCall?.method, 'share');
      expect(shareCall?.arguments['subject'], contains(b.name));
      final sharedText = shareCall?.arguments['text'];
      expect(sharedText, contains(legacyWarning));
      expect(sharedText, contains(b.id));
      expect(sharedText, contains('"location"'));
      expect(sharedText, isNot(contains(a.id)));
      await tester.tap(find.text('Delete'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Newest ride'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(Hive.box('runLoggerBugReports').length, 2);
      await pumpIo(tester, () async {
        await Hive.box('runLoggerBugReports').flush();
      });
      expect(
        (Hive.box(
                  'runLoggerBugReports',
                ).values.singleWhere((v) => (v as RunLog).runId == b.id)
                as RunLog)
            .reviewed,
        isTrue,
      );
      await tester.tap(find.text('Newest ride'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Delete'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Delete'));
      await tester.pump(const Duration(milliseconds: 300));
      await pumpIo(tester, () async {
        await Hive.box('runLoggerBugReports').flush();
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpIo(tester, () async {
        await Hive.close();
        final box = await Hive.openBox('runLoggerBugReports');
        expect(box.length, 1);
        expect((box.values.single as RunLog).runId, a.id);
        final runs = await Hive.openBox<Run>('runs');
        expect(runs.values.map((r) => r.id), unorderedEquals([a.id, b.id]));
      });
    },
  );
}
