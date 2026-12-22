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
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../../support/test_hive_store.dart';
import '../../support/fixtures.dart';
import '../../support/scripted_http_fixture.dart';
import '../../support/widget_harness.dart';

void main() {
  final store = TestHiveStore();
  setUp(() async {
    await store.open();
    FlutterSecureStorage.setMockInitialValues({
      'trackingUrl': 'https://baseline.invalid/upload',
      'username': 'dummy-user',
      'password': 'dummy-pass',
      'sendDeviceHash': 'false',
      'sendDeviceInfo': 'false',
    });
  });
  tearDown(store.close);

  Future<BuildContext> showHost(WidgetTester tester) async {
    late BuildContext host;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              host = context;
              return const Text('Synthetic upload workflow');
            },
          ),
        ),
      ),
    );
    return host;
  }

  timedWidgetTest('mixed 413 retries persist only acknowledged records', (
    tester,
  ) async {
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final a = trackingFixture(id: 'selected-a', name: 'Selected A');
    final b = trackingFixture(id: 'selected-b', name: 'Selected B');
    final active = trackingFixture(id: 'active', name: 'Ongoing ride');
    final activeBefore = active.toJson();
    await tester.runAsync(() async {
      for (final run in [a, b, active]) {
        history.addRun(run);
      }
      await Hive.box<Run>('runs').flush();
    });
    final host = await showHost(tester);
    final transport = ScriptedHttpFixture([413, 200, 500]);
    await tester.runAsync(() async {
      await HttpOverrides.runZoned(
        () => history.uploadSelectedRuns(host, {
          a.id,
          b.id,
          active.id,
        }, activeRunId: active.id),
        createHttpClient: (_) => transport,
      );
      await Hive.box<Run>('runs').flush();
    });
    await tester.pump();
    expect(transport.requests, hasLength(3));
    expect(
      (transport.requests.first.payload['runs'] as List).map((r) => r['id']),
      unorderedEquals([a.id, b.id]),
    );
    final singles = transport.requests.skip(1).toList();
    expect(
      singles.map((r) => (r.payload['runs'] as List).single['id']),
      unorderedEquals([a.id, b.id]),
    );
    for (final request in transport.requests) {
      expect(request.url.path, '/upload');
      expect(
        request.headers.values['authorization'],
        'Basic ZHVtbXktdXNlcjpkdW1teS1wYXNz',
      );
      expect(request.headers.values['content-type'], 'application/json');
      final records = request.payload['runs'] as List;
      expect(request.payload.keys, ['runs']);
      for (final record in records) {
        final source = [a, b].singleWhere((r) => r.id == record['id']);
        expect(
          normalizeWireDates(record),
          expectedTrackingJson(id: source.id, name: source.name),
        );
      }
    }
    final successId = (singles.first.payload['runs'] as List).single['id'];
    final failedId = (singles.last.payload['runs'] as List).single['id'];
    final failed = [a, b].singleWhere((r) => r.id == failedId);
    expect(
      find.text('Some Uploads failed:\n${failed.name} (Code 500)'),
      findsOneWidget,
    );
    expect(history.isUploading, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await store.reopenRecords();
      final records = Hive.box<Run>('runs').values.toList();
      expect(records.singleWhere((r) => r.id == successId).isSynced, isTrue);
      expect(records.singleWhere((r) => r.id == failedId).isSynced, isFalse);
      expect(
        records.singleWhere((r) => r.id == active.id).toJson(),
        activeBefore,
      );
    });
  });

  timedWidgetTest('pending upload completes safely after its page is removed', (
    tester,
  ) async {
    final history = TrackingHistoryProvider();
    addTearDown(history.dispose);
    final selected = trackingFixture();
    final other = trackingFixture(id: 'unselected', name: 'Other ride');
    final otherBefore = other.toJson();
    await tester.runAsync(() async {
      history.addRun(selected);
      history.addRun(other);
      await Hive.box<Run>('runs').flush();
    });
    final host = await showHost(tester);
    late Completer<void> gate;
    late ScriptedHttpFixture transport;
    late Future<void> upload;
    await tester.runAsync(() async {
      gate = Completer<void>();
      transport = ScriptedHttpFixture([200], responseGate: gate);
      upload = HttpOverrides.runZoned(
        () =>
            history.uploadSelectedRuns(host, {selected.id}, activeRunId: null),
        createHttpClient: (_) => transport,
      );
      await transport.requestStarted.future.timeout(const Duration(seconds: 2));
    });
    expect(history.isUploading, isTrue);
    expect(selected.isSynced, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(host.mounted, isFalse);
    await tester.runAsync(() async {
      gate.complete();
      await upload.timeout(const Duration(seconds: 2));
      await Hive.box<Run>('runs').flush();
      await store.reopenRecords();
      final records = Hive.box<Run>('runs').values.toList();
      expect(records.singleWhere((r) => r.id == selected.id).isSynced, isTrue);
      expect(
        records.singleWhere((r) => r.id == other.id).toJson(),
        otherBefore,
      );
    });
    expect(history.isUploading, isFalse);
    expect(transport.requests, hasLength(1));
    expect(
      (transport.requests.single.payload['runs'] as List).single['id'],
      selected.id,
    );
    expect(normalizeWireDates(transport.requests.single.payload), {
      'runs': [expectedTrackingJson()],
    });
    await tester.pump();
  });
}
