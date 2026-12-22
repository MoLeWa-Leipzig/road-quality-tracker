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

import 'package:flutter_background_service/flutter_background_service.dart';

import 'label_controller.dart';
import 'run_tracker.dart';

class RecordingForeground {
  RecordingForeground._();

  static final _pending = Expando<Set<ForegroundStart>>();

  static ForegroundStart start(FlutterBackgroundService service) {
    final pending = _pending[service] ??= <ForegroundStart>{};
    final start = ForegroundStart._(service, pending);
    pending.add(start);
    try {
      service.invoke('startAsForeground');
    } catch (_) {
      pending.remove(start);
      rethrow;
    }
    return start;
  }

  static void stopIfIdle(FlutterBackgroundService service) {
    if (_pending[service]?.isNotEmpty ?? false) return;
    if (RunTracker.runIsActive.value ||
        RunTracker.activeRunId.value != null ||
        LabelingController.activeRunId.value != null) {
      return;
    }
    service.invoke('stopForeground');
  }
}

/// Keeps a startup request pending until its recording begins or is cancelled.
class ForegroundStart {
  final FlutterBackgroundService _service;
  final Set<ForegroundStart> _pending;
  bool _finished = false;

  ForegroundStart._(this._service, this._pending);

  void commit() {
    if (_finished) return;
    _finished = true;
    _pending.remove(this);
  }

  void cancel() {
    if (_finished) return;
    commit();
    RecordingForeground.stopIfIdle(_service);
  }
}
