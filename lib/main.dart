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
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/services/background_service.dart';
import 'package:road_quality_tracker/services/config_migration_service.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';

import 'services/run_history_provider.dart';
import 'pages/permission_gate.dart';
import 'models/run.dart';
import 'models/run_point.dart';
import 'models/location_spec.dart';
import 'models/dimension_spec.dart';
import 'utils/app_log.dart';

const _log = AppLog('Startup');

Future<void> startServiceAndWait(
  FlutterBackgroundService backgroundService,
) async {
  final completer = Completer<void>();
  await backgroundService.startService();

  final readinessTimer = Timer.periodic(const Duration(milliseconds: 100), (
    timer,
  ) async {
    final running = await backgroundService.isRunning();
    if (running) {
      if (!completer.isCompleted) {
        _log.info('Background service is ready.');
        timer.cancel();
        completer.complete();
      }
    }
  });

  return completer.future
      .timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          _log.warning('Background service readiness timed out.');
          if (!completer.isCompleted) {
            completer.complete();
          }
          return;
        },
      )
      .whenComplete(readinessTimer.cancel);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  Hive.registerAdapter(RunAdapter());
  Hive.registerAdapter(RunTypeAdapter());
  Hive.registerAdapter(RunPointAdapter());
  Hive.registerAdapter(LabeledPointAdapter());
  Hive.registerAdapter(RoadLabelAdapter());
  Hive.registerAdapter(LabelEventAdapter());
  Hive.registerAdapter(DimensionalSpecAdapter());
  Hive.registerAdapter(LocationSpecAdapter());
  Hive.registerAdapter(RunLogAdapter());
  await Hive.openBox<Run>('runs');
  await Hive.openBox<Run>('sessions');

  final trackingHistory = TrackingHistoryProvider();
  final labelingHistory = LabelingHistoryProvider();

  final storage = const FlutterSecureStorage();
  await ConfigMigrationService(storage).ensureRoutesMigrated();

  final runLogger = await RunLogger.create(trackingHistory);
  final runTracker = RunTracker.create(runLogger);
  final LabelingController labelingController = LabelingController();

  final backgroundService = await initService();
  await startServiceAndWait(backgroundService);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => trackingHistory),
        ChangeNotifierProvider(create: (_) => labelingHistory),
      ],
      child: RoadQualityTrackerApp(
        backgroundService: backgroundService,
        runLogger: runLogger,
        runTracker: runTracker,
        labelingController: labelingController,
      ),
    ),
  );
}

class RoadQualityTrackerApp extends StatelessWidget {
  final FlutterBackgroundService backgroundService;
  final RunLogger runLogger;
  final RunTracker runTracker;
  final LabelingController labelingController;

  const RoadQualityTrackerApp({
    super.key,
    required this.backgroundService,
    required this.runLogger,
    required this.runTracker,
    required this.labelingController,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Road Quality Tracker',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: PermissionGate(
        backgroundService: backgroundService,
        runLogger: runLogger,
        runTracker: runTracker,
        labelingController: labelingController,
      ),
    );
  }
}
