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

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import 'package:intl/intl.dart';
import 'package:road_quality_tracker/models/dimension_spec.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/location_spec.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/models/run_point.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

// Fresh test-owned files and controlled plugin state, never app storage.
class TestHiveStore {
  late Directory directory;
  Future<void> Function()? beforeStorageClose;

  Future<void> open() async {
    directory = await Directory.systemTemp.createTemp('rqt-test-');
    Hive.init(directory.path);
    void register<T>(TypeAdapter<T> adapter) {
      if (!Hive.isAdapterRegistered(adapter.typeId)) {
        Hive.registerAdapter<T>(adapter);
      }
    }

    register(RunAdapter());
    register(RunTypeAdapter());
    register(RunPointAdapter());
    register(LabeledPointAdapter());
    register(RoadLabelAdapter());
    register(LabelEventAdapter());
    register(DimensionalSpecAdapter());
    register(LocationSpecAdapter());
    register(RunLogAdapter());
    await Hive.openBox<Run>('runs');
    await Hive.openBox<Run>('sessions');
    await Hive.openBox('settings');
    FlutterSecureStorage.setMockInitialValues({});
    Intl.defaultLocale = 'en_US';
    RunTracker.runIsActive.value = false;
    RunTracker.activeRunId.value = null;
    LabelingController.activeRunId.value = null;
  }

  Future<void> close() async {
    await beforeStorageClose?.call();
    await Hive.close();
    await directory.delete(recursive: true);
    Intl.defaultLocale = null;
    HttpOverrides.global = null;
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> reopenRecords() async {
    await beforeStorageClose?.call();
    await Hive.close();
    await Hive.openBox<Run>('runs');
    await Hive.openBox<Run>('sessions');
  }
}
