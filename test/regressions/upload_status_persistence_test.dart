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
import 'package:road_quality_tracker/config/history_config.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/fixtures.dart';
import '../support/workflow_harness.dart';

class _HeldRun extends Run {
  final started = Completer<void>();
  final release = Completer<bool>();
  late Future<Object?> observedSave;

  _HeldRun(RunType type)
    : super(
        id: 'selected',
        name: 'Selected',
        startTime: fixtureTime,
        isSynced: false,
        runType: type,
        vehicleType: type == RunType.tracking ? 'Bike' : null,
      );

  @override
  Future<void> save() {
    final pending = _save();
    observedSave = pending.then<Object?>((_) => null, onError: (Object e) => e);
    return pending;
  }

  Future<void> _save() async {
    started.complete();
    if (!await release.future) {
      throw StateError('Synthetic status-write failure');
    }
    await super.save();
  }
}

// Isolate local acknowledgement from the already-covered HTTP protocol.
class _AcceptedHistory extends HistoryProvider {
  final bool fallback;
  int calls = 0;

  _AcceptedHistory(HistoryConfig config, this.fallback) : super(config: config);

  @override
  Future<UploadResult> makeUploadApiCall(String runsJson, String urlKey) async {
    calls++;
    return fallback && calls == 1
        ? UploadResult(false, 413)
        : UploadResult(true, 200);
  }
}

void main() {
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  for (final config in [HistoryConfig.tracking, HistoryConfig.labeling]) {
    for (final fallback in [false, true]) {
      for (final failSave in [false, true]) {
        testWidgets(
          '${config.mode.name} ${fallback ? "single retry" : "bulk"} upload '
          'awaits ${failSave ? "failed" : "successful"} local status save',
          (tester) async {
            final type =
                config.mode == HistoryMode.tracking
                    ? RunType.tracking
                    : RunType.labeling;
            final selected = _HeldRun(type);
            final other = Run(
              id: 'unselected',
              name: 'Other',
              startTime: fixtureTime,
              isSynced: false,
              runType: type,
              vehicleType: type == RunType.tracking ? 'Bike' : null,
            );
            final otherBefore = other.toJson();
            final history = _AcceptedHistory(config, fallback);
            await tester.runAsync(() async {
              history.addRun(selected);
              history.addRun(other);
              await Hive.box<Run>(config.boxName).flush();
            });
            late BuildContext host;
            await tester.pumpWidget(
              testApp(
                Scaffold(
                  body: Builder(
                    builder: (context) {
                      host = context;
                      return const Text('Synthetic upload status fixture');
                    },
                  ),
                ),
              ),
            );
            late Future<void> upload;
            var finished = false;
            try {
              await tester.runAsync(() async {
                upload = history
                    .uploadSelectedRuns(host, {selected.id}, activeRunId: null)
                    .then((_) {
                      finished = true;
                    });
              });
              await pumpIo(tester, () => selected.started.future);
              await tester.pump();
              expect(history.isUploading, isTrue);
              expect(finished, isFalse);
              expect(find.textContaining('Upload successful'), findsNothing);

              await pumpIo(tester, () async {
                selected.release.complete(!failSave);
                await upload;
                await Hive.box<Run>(config.boxName).flush();
              });
              await tester.pump();
              expect(finished, isTrue);
              expect(history.isUploading, isFalse);
              expect(selected.isSynced, !failSave);
              expect(history.calls, fallback ? 2 : 1);
              final message =
                  failSave
                      ? (fallback
                          ? 'Some Uploads failed:\nSelected (Sync status could not be saved)'
                          : 'Upload accepted, but sync status could not be saved.')
                      : (fallback
                          ? 'Upload successful after retry!'
                          : 'Upload successful!');
              expect(find.text(message), findsOneWidget);
              if (failSave) {
                expect(find.textContaining('Upload successful'), findsNothing);
              }
              final saved = await pumpIo(tester, () => selected.observedSave);
              expect(saved, failSave ? isStateError : isNull);

              await tester.pumpWidget(const SizedBox.shrink());
              await pumpIo(tester, store.reopenRecords);
              final records = Hive.box<Run>(config.boxName).values;
              expect(
                records.singleWhere((r) => r.id == selected.id).isSynced,
                !failSave,
              );
              expect(
                records.singleWhere((r) => r.id == other.id).toJson(),
                otherBefore,
              );
            } finally {
              if (!selected.release.isCompleted) {
                selected.release.complete(true);
              }
              await pumpIo(tester, () async {
                await upload;
                await selected.observedSave;
                await Hive.box<Run>(config.boxName).flush();
              });
              await tester.pumpWidget(const SizedBox.shrink());
              history.dispose();
            }
          },
        );
      }
    }
  }
}
