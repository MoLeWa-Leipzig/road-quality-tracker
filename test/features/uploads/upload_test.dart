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
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/config/history_config.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../../support/test_hive_store.dart';
import '../../support/fixtures.dart';
import '../../support/http_fixture.dart';
import '../../support/widget_harness.dart';

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  Future<void> exercise(
    WidgetTester tester, {
    required HistoryConfig config,
    required HttpFixture transport,
    required bool credentials,
    required String expectedMessage,
    required bool success,
  }) async {
    final history = HistoryProvider(config: config);
    addTearDown(history.dispose);
    final selected =
        config.mode == HistoryMode.tracking
            ? trackingFixture()
            : labelingFixture();
    final unselected =
        config.mode == HistoryMode.tracking
            ? trackingFixture(id: 'unselected', name: 'Other')
            : Run(
              id: 'unselected',
              name: 'Other',
              startTime: fixtureTime,
              isSynced: false,
              runType: RunType.labeling,
            );
    await tester.runAsync(() async {
      history.addRun(selected);
      history.addRun(unselected);
      await Hive.box<Run>(config.boxName).flush();
    });
    FlutterSecureStorage.setMockInitialValues(
      credentials
          ? {
            'trackingUrl': 'https://baseline.invalid/upload',
            'labelingUrl': 'https://baseline.invalid/upload-labels',
            'username': 'dummy-user',
            'password': 'dummy-pass',
            'sendDeviceHash': 'false',
            'sendDeviceInfo': 'false',
          }
          : {},
    );
    late BuildContext host;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              host = context;
              return const Text('Synthetic upload fixture');
            },
          ),
        ),
      ),
    );
    final busy = <bool>[];
    void listener() => busy.add(history.isUploading);
    history.addListener(listener);
    await tester.runAsync(() async {
      await HttpOverrides.runZoned(
        () =>
            history.uploadSelectedRuns(host, {selected.id}, activeRunId: null),
        createHttpClient: (_) => transport,
      );
      await Hive.box<Run>(config.boxName).flush();
    });
    await tester.pump();
    expect(find.text(expectedMessage), findsOneWidget);
    expect(selected.isSynced, success);
    expect(unselected.isSynced, isFalse);
    expect(busy.first, isTrue);
    expect(busy.last, isFalse);
    expect(history.isUploading, isFalse);
    history.removeListener(listener);
    if (credentials) {
      expect(transport.requests.length, 1);
      final request = transport.requests.single;
      expect(request.url.path, '/${config.apiSuffix}');
      if (transport.connectionError) {
        expect(
          request.bytes,
          isEmpty,
          reason: 'Connection failed before a request body could be sent.',
        );
        expect(request.headers.values, isEmpty);
      } else {
        expect(request.headers.values['content-type'], 'application/json');
        expect(
          request.headers.values['authorization'],
          'Basic ZHVtbXktdXNlcjpkdW1teS1wYXNz',
        );
        expect(
          normalizeWireDates(request.payload),
          {
            config.mode == HistoryMode.tracking ? 'runs' : 'sessions': [
              config.mode == HistoryMode.tracking
                  ? expectedTrackingJson()
                  : expectedLabelingJson(),
            ],
          },
          reason: 'Only selected records; opted-out metadata is absent.',
        );
      }
    } else {
      expect(transport.requests, isEmpty);
    }
    await tester.runAsync(() => Hive.box<Run>(config.boxName).flush());
    await tester.pumpWidget(const SizedBox.shrink());
  }

  timedWidgetTest(
    'missing credentials send no transport request or false success',
    (tester) async {
      await exercise(
        tester,
        config: HistoryConfig.tracking,
        transport: HttpFixture(),
        credentials: false,
        success: false,
        expectedMessage: 'Please provide your credentials in the settings!',
      );
    },
  );
  timedWidgetTest(
    'successful tracking upload sends selection and marks only it synced',
    (tester) async {
      await exercise(
        tester,
        config: HistoryConfig.tracking,
        transport: HttpFixture(),
        credentials: true,
        success: true,
        expectedMessage: 'Upload successful!',
      );
    },
  );
  timedWidgetTest('rejected labeling upload preserves unsynced records', (
    tester,
  ) async {
    await exercise(
      tester,
      config: HistoryConfig.labeling,
      transport: HttpFixture(status: 401),
      credentials: true,
      success: false,
      expectedMessage: 'Upload failed (Code 401).',
    );
  });
  timedWidgetTest('connection failure clears busy state without success', (
    tester,
  ) async {
    await exercise(
      tester,
      config: HistoryConfig.tracking,
      transport: HttpFixture(connectionError: true),
      credentials: true,
      success: false,
      expectedMessage: 'Connection error: Server not reachable.',
    );
  });
}
