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
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/pages/labeling_page.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/ui_harness.dart';

class _ObservedNotifier<T> extends ValueNotifier<T> {
  _ObservedNotifier(super.value);

  final _listeners = <VoidCallback>[];
  int get listenerCount => _listeners.length;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _listeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _listeners.remove(listener);
  }

  void emit() => notifyListeners();
}

class _PageController extends LabelingController {
  final _session = _ObservedNotifier(false);
  final _paused = _ObservedNotifier(false);
  final _label = _ObservedNotifier<RoadLabel?>(null);
  final _time = _ObservedNotifier<DateTime?>(null);
  final _point = _ObservedNotifier<LabeledPoint?>(null);
  final _index = _ObservedNotifier<int?>(null);

  @override
  _ObservedNotifier<bool> get sessionActive => _session;
  @override
  _ObservedNotifier<bool> get isPaused => _paused;
  @override
  _ObservedNotifier<RoadLabel?> get currentLabel => _label;
  @override
  _ObservedNotifier<DateTime?> get lastActionTimestamp => _time;
  @override
  _ObservedNotifier<LabeledPoint?> get lastSavedPoint => _point;
  @override
  _ObservedNotifier<int?> get lastSavedPointIndex => _index;

  Map<String, _ObservedNotifier<Object?>> get observed => {
    'session': _session,
    'pause': _paused,
    'label': _label,
    'time': _time,
    'point': _point,
    'index': _index,
  };

  // Exercise page ownership without starting native location subscriptions.
  @override
  Future<void> init() async {}
}

void main() {
  testWidgets('labeling page releases only its listeners on each visit', (
    tester,
  ) async {
    await configureView(tester);
    final store = TestHiveStore();
    await tester.runAsync(store.open);
    final history = LabelingHistoryProvider();
    final controller = _PageController();
    var externalNotifications = 0;
    void externalListener() => externalNotifications++;
    for (final notifier in controller.observed.values) {
      notifier.addListener(externalListener);
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.dispose();
      for (final notifier in controller.observed.values) {
        notifier.removeListener(externalListener);
        notifier.dispose();
      }
      history.dispose();
      await tester.runAsync(store.close);
    });

    for (var visit = 0; visit < 2; visit++) {
      await tester.pumpWidget(
        testApp(
          ChangeNotifierProvider<LabelingHistoryProvider>.value(
            value: history,
            child: LabelingPage(
              labelingController: controller,
              backgroundService: UnusedBackgroundService(),
            ),
          ),
        ),
      );
      for (final entry in controller.observed.entries) {
        expect(entry.value.listenerCount, 2, reason: entry.key);
        entry.value.emit();
      }
      await tester.pump();
      expect(externalNotifications, (visit * 2 + 1) * 6);

      await tester.pumpWidget(const SizedBox.shrink());
      for (final entry in controller.observed.entries) {
        expect(entry.value.listenerCount, 1, reason: entry.key);
        entry.value.emit();
      }
      await tester.pump();
      expect(externalNotifications, (visit + 1) * 12);
      expect(tester.takeException(), isNull);
    }
  });
}
