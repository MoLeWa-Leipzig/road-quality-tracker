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

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/config/history_config.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

class _ControlledHistory extends HistoryProvider {
  int writes = 0;
  bool failNextWrite = false;
  Completer<void>? writeCompletion;

  _ControlledHistory(HistoryConfig config) : super(config: config);

  @override
  Future<void> updateRun(
    Run run, {
    String? name,
    String? vehicleType,
    List<String>? tags,
  }) async {
    writes++;
    if (failNextWrite) {
      failNextWrite = false;
      throw const FileSystemException('Synthetic recording write failure');
    }
    final completion = writeCompletion;
    await super.updateRun(
      run,
      name: name,
      vehicleType: vehicleType,
      tags: tags,
    );
    await completion?.future;
  }
}

class _FailingRunAdapter extends RunAdapter {
  final bool Function() shouldFail;

  _FailingRunAdapter(this.shouldFail);

  @override
  void write(BinaryWriter writer, Run run) {
    if (shouldFail()) {
      throw const FileSystemException('Synthetic recording write failure');
    }
    super.write(writer, run);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();

  group('recording checkpoints', () {
    setUp(store.open);
    tearDown(store.close);

    for (final config in [HistoryConfig.tracking, HistoryConfig.labeling]) {
      Run recording() =>
          config.mode == HistoryMode.tracking
              ? trackingFixture()
              : labelingFixture();

      test(
        '${config.mode.name} checkpoint updates its ID and reopens',
        () async {
          final history = HistoryProvider(config: config);
          addTearDown(history.dispose);
          final active = recording();
          final other = Run(
            id: 'unrelated-recording',
            name: 'Other recording',
            startTime: fixtureTime,
            isSynced: false,
            runType: active.runType,
            vehicleType: active.vehicleType,
          );
          await history.saveRecordingSnapshot(active);
          await history.addRun(other);
          final expectedOther = other.toJson();

          active.name = 'Updated recording';
          active.tags.add('Later checkpoint');
          await history.saveRecordingSnapshot(active);
          final expectedActive = active.copy().toJson();
          await store.reopenRecords();

          final records = Hive.box<Run>(config.boxName).values.toList();
          expect(records.map((run) => run.id), [active.id, other.id]);
          expect(records.first.toJson(), expectedActive);
          expect(records.last.toJson(), expectedOther);
        },
      );

      test(
        '${config.mode.name} failed checkpoint retries and final save fails visibly',
        () async {
          final history = _ControlledHistory(config);
          addTearDown(history.dispose);
          final messages = <String?>[];
          final originalPrint = debugPrint;
          debugPrint = (message, {wrapWidth}) => messages.add(message);
          addTearDown(() => debugPrint = originalPrint);
          final active = recording();

          history.failNextWrite = true;
          await history.saveRecordingSnapshot(active);
          expect(
            messages,
            contains(
              '[WARN] [History:${config.mode.name}] Could not save recording snapshot (FileSystemException).',
            ),
          );
          expect(
            messages.join(),
            isNot(contains('Synthetic recording write failure')),
          );
          expect(Hive.box<Run>(config.boxName).values, isEmpty);

          active.tags.add('Retried checkpoint');
          await history.saveRecordingSnapshot(active);
          history.failNextWrite = true;
          await expectLater(
            history.updateRun(active),
            throwsA(isA<FileSystemException>()),
          );
          await store.reopenRecords();

          final saved = Hive.box<Run>(config.boxName).values.single;
          expect(saved.id, active.id);
          expect(saved.tags, active.tags);
        },
      );

      test(
        '${config.mode.name} pending checkpoint permits an explicit final save',
        () async {
          final history = _ControlledHistory(config);
          addTearDown(history.dispose);
          final active = recording();
          final release = Completer<void>();
          history.writeCompletion = release;
          final pending = history.saveRecordingSnapshot(active);
          try {
            await Hive.box<Run>(config.boxName).flush();
            active.name = 'Completed recording';
            await history.saveRecordingSnapshot(active);
            expect(history.writes, 1);

            history.writeCompletion = null;
            await history.updateRun(active, tags: ['Final tags']);
            expect(history.writes, 2);
          } finally {
            release.complete();
            await pending;
          }

          await store.reopenRecords();
          final saved = Hive.box<Run>(config.boxName).values.single;
          expect(saved.name, 'Completed recording');
          expect(saved.tags, ['Final tags']);
        },
      );
    }
  });

  testWidgets('leaving tracking during stop preserves the last point', (
    tester,
  ) async {
    final h = WorkflowHarness();
    await h.open(tester);
    await h.startTracking(tester);
    await h.inputs.sample(tester, latitude: 0.003);

    final stopping = h.tracker.endRun();
    await h.tab(tester, 'History');
    await pumpIo(tester, () => stopping);
    await pumpIo(tester, h.store.reopenRecords);

    final saved = Hive.box<Run>('runs').values.single;
    expect(saved.runPoints.last.location.latitude, 0.003);
    expect(saved.endTime, saved.runPoints.last.timestamp);
  });

  for (final labeling in [false, true]) {
    testWidgets(
      '${labeling ? "labeling" : "tracking"} retries failed initial and periodic checkpoints',
      (tester) async {
        final h = WorkflowHarness();
        await h.open(tester);
        var failureReported = Completer<void>();
        var failWrites = true;
        final adapter = _FailingRunAdapter(() => failWrites);
        final originalPrint = debugPrint;
        try {
          debugPrint = (message, {wrapWidth}) {
            originalPrint(message, wrapWidth: wrapWidth);
            if (message?.contains('Could not save recording snapshot') ==
                    true &&
                !failureReported.isCompleted) {
              failureReported.complete();
            }
          };
          Hive.registerAdapter<Run>(adapter, override: true);
          addTearDown(
            () => Hive.registerAdapter<Run>(RunAdapter(), override: true),
          );

          if (labeling) {
            await h.startLabeling(tester);
          } else {
            await h.startTracking(tester);
          }
          await pumpIo(tester, () => failureReported.future);
          final boxName = labeling ? 'sessions' : 'runs';
          final active =
              labeling ? h.controller.activeRun! : h.tracker.activeRun!;
          expect(tester.takeException(), isNull);
          expect(Hive.box<Run>(boxName).values, isEmpty);

          failWrites = false;
          await tester.pump(const Duration(seconds: 13));
          await pumpIo(tester, () => Hive.box<Run>(boxName).flush());
          expect(Hive.box<Run>(boxName).values.single.id, active.id);

          failWrites = true;
          active.name = 'Retained after failure';
          failureReported = Completer<void>();
          await tester.pump(const Duration(seconds: 13));
          await pumpIo(tester, () => failureReported.future);
          expect(tester.takeException(), isNull);
          expect(
            labeling ? h.controller.runIsActive : h.tracker.activeRun != null,
            isTrue,
          );

          failWrites = false;
          await tester.pump(const Duration(seconds: 13));
          await pumpIo(tester, () => Hive.box<Run>(boxName).flush());
          final saved = Hive.box<Run>(boxName).values.single;
          expect(saved.id, active.id);
          expect(saved.name, 'Retained after failure');
          expect(tester.takeException(), isNull);
        } finally {
          failWrites = false;
          debugPrint = originalPrint;
          await pumpIo(tester, () async {
            if (h.controller.runIsActive) await h.controller.endRun();
            if (h.tracker.activeRun != null) await h.tracker.endRun();
            await Hive.box<Run>('runs').flush();
            await Hive.box<Run>('sessions').flush();
          });
        }
      },
    );
  }
}
