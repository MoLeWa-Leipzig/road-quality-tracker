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

import '../utils/vehicle_icons.dart';
import '../config/log_storage_keys.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:hive/hive.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/recording_foreground.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/widgets/add_tags_dialog.dart';
import 'package:road_quality_tracker/widgets/session_header.dart';
import '../models/dimension_spec.dart';
import '../models/run_point.dart';
import '../models/run.dart';
import '../services/run_tracker.dart';
import '../services/run_history_provider.dart';
import '../widgets/sensor_preview.dart';
import '../widgets/vehicle_type_dialog.dart';
import '../utils/app_log.dart';

class TrackingPage extends StatefulWidget {
  final RunTracker runTracker;
  final RunLogger logger;
  final FlutterBackgroundService backgroundService;

  const TrackingPage({
    super.key,
    required this.runTracker,
    required this.backgroundService,
    required this.logger,
  });

  @override
  State<TrackingPage> createState() => _TrackingPageState();
}

class _TrackingPageState extends State<TrackingPage> {
  static const _log = AppLog('TrackingPage');

  late final RunTracker runTracker;
  late RunLogger logger;
  late final FlutterBackgroundService backgroundService;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    runTracker = widget.runTracker;
    logger = widget.logger;
    runTracker.init();
    backgroundService = widget.backgroundService;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await logger.runDiagnosticCheck(() async {
        final runHistory = Provider.of<TrackingHistoryProvider>(
          context,
          listen: false,
        );
        if (!logger.hasShownBugPopup) {
          final lastUnreviewed = await logger.getMostRecentUnreviewedLog();
          if (!mounted) return;
          final Run? lastRun = runHistory.getMostRecentRun();
          if (lastUnreviewed != null &&
              lastRun != null &&
              lastUnreviewed.runId == lastRun.id) {
            _showBugLogDialog(lastUnreviewed);
            logger.markBugPopupShown();
          }
        }
      });
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> checkLastRunForBugs(BuildContext context, Run run) {
    return logger.runDiagnosticCheck(() async {
      final bugBox = await Hive.openBox(LogStorageKeys.bugReportsBox);
      final latestLog = bugBox.values.cast<RunLog>().lastOrNull;
      await bugBox.close();

      if (!mounted) return;

      if (latestLog != null &&
          !latestLog.reviewed &&
          latestLog.runId == run.id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showBugLogDialog(latestLog);
        });
      }
      await updateUnreviewedLogState();
    });
  }

  void _showBugLogDialog(RunLog log) {
    showDialog(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text("Warning detected"),
            content: const Text(
              "A warning occurred during your last run.\nWould you like to view the log?",
            ),
            actions: [
              TextButton(
                child: const Text("Later"),
                onPressed: () => Navigator.pop(context),
              ),
              ElevatedButton(
                child: const Text("View log"),
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LogPage()),
                  );
                },
              ),
            ],
          ),
    );
  }

  Future<String?> selectVehicleType(BuildContext context) {
    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const VehicleTypeDialog(),
    );
  }

  void _stopRun() async {
    logger.logEvent('[TRACKING PAGE] Tapped StopRun button. Initiate end.');
    Run? completedRun = await runTracker.endRun();
    RecordingForeground.stopIfIdle(backgroundService);
    if (completedRun != null && mounted) {
      final history = context.read<TrackingHistoryProvider>();
      final savedTags = await showAddTagsDialog(
        context,
        'Run',
        onSave: (tags) async {
          if (!mounted) return;
          await history.updateRun(completedRun, tags: tags);
        },
      );

      if (savedTags != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Saved! Check your tracking history.",
              textAlign: TextAlign.center,
            ),
            duration: Duration(seconds: 1),
            backgroundColor: Theme.of(context).colorScheme.secondary,
          ),
        );
        checkLastRunForBugs(context, completedRun);
      }
    }
  }

  void _startRun() {
    setState(() => _isLoading = true);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      ForegroundStart? startup;
      try {
        if (!mounted) return;
        final vehicleType = await selectVehicleType(context);

        if (vehicleType == null || !mounted) return;
        startup = RecordingForeground.start(backgroundService);
        await Future.delayed(Duration(milliseconds: 300));
        if (!mounted) return;

        await runTracker.startRun(
          vehicleType,
          context.read<TrackingHistoryProvider>(),
        );
        startup.commit();
      } catch (e) {
        _log.error('Run start failed (${e.runtimeType}).');
      } finally {
        if (mounted) setState(() => _isLoading = false);
        startup?.cancel();
      }
    });
  }

  void toggleRun() async {
    if (runTracker.isReady.value) {
      if (RunTracker.runIsActive.value) {
        _stopRun();
      } else {
        _startRun();
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "We can't access your location. Please check the app's permissions in your system settings.",
          ),
          duration: Duration(seconds: 4),
          behavior: SnackBarBehavior.fixed,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ColorScheme appColorScheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: RunTracker.runIsActive,
      builder: (context, runIsActive, _) {
        String buttonText = runIsActive ? 'End run' : 'Start run';
        Color buttonColor =
            runIsActive ? appColorScheme.secondary : appColorScheme.primary;
        Color buttonTextColor =
            runIsActive ? appColorScheme.onSecondary : appColorScheme.onPrimary;

        return Stack(
          children: [
            Scaffold(
              backgroundColor: Theme.of(context).colorScheme.surfaceBright,
              body: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SafeArea(
                    child: SessionHeader(
                      title:
                          runIsActive
                              ? 'Tracking in progress'
                              : 'Start a run to begin tracking.',
                      titleColor: Theme.of(context).colorScheme.primary,
                      subtitle:
                          runIsActive
                              ? 'Monitoring movement and location…'
                              : 'Currently showing connected sensors…',
                    ),
                  ),
                  if (!runIsActive)
                    Expanded(
                      child: Center(
                        child: PreRunSensorCard(runTracker: runTracker),
                      ),
                    ),
                  if (runIsActive)
                    Expanded(
                      child: Center(
                        child: ValueListenableBuilder<RunPoint?>(
                          valueListenable: runTracker.lastPoint,
                          builder:
                              (context, point, _) => Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  children: [
                                    SizedBox(height: 50),
                                    buildRunSensorCard(
                                      context,
                                      runTracker.activeRun!,
                                      point,
                                    ),
                                  ],
                                ),
                              ),
                        ),
                      ),
                    ),
                  ValueListenableBuilder<bool>(
                    valueListenable: runTracker.isReady,
                    builder: (context, isReady, _) {
                      return Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ElevatedButton(
                                onPressed:
                                    (_isLoading || !isReady) ? null : toggleRun,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: buttonColor,
                                  foregroundColor: buttonTextColor,
                                  textStyle:
                                      Theme.of(context).textTheme.titleMedium,
                                  elevation: 7,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24.0,
                                    vertical: 16.0,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(buttonText),
                              ),
                            ],
                          ),
                          SizedBox(height: 50),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (!isReady)
                                Icon(
                                  Icons.hourglass_top,
                                  size: 14,
                                  color: Colors.grey,
                                ),
                              const SizedBox(width: 4),
                              Text(
                                !isReady ? "Setting up sensors.." : "",
                                style: Theme.of(
                                  context,
                                ).textTheme.labelMedium?.copyWith(
                                  color: Colors.grey,
                                  fontStyle: FontStyle.italic,
                                ),
                                textAlign: TextAlign.end,
                              ),
                              const SizedBox(width: 6),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  SizedBox(height: 10),
                ],
              ),
            ),
            if (_isLoading)
              Container(
                color: Colors.black.withAlpha(50),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        );
      },
    );
  }
}

Widget buildRunSensorCard(BuildContext context, Run run, RunPoint? point) {
  final vehicleType = run.vehicleType;
  final vehicleIcon = vehicleIconFor(vehicleType);
  final labelStyle = Theme.of(
    context,
  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 16);
  final valueStyle = Theme.of(
    context,
  ).textTheme.bodyMedium?.copyWith(color: Colors.black87, fontSize: 16);
  final monoStyle = TextStyle(color: Colors.black87, fontSize: 16);

  Widget buildRow(String label, String? value, [Color? color]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: labelStyle),
          Text(
            value ?? '--',
            style:
                color != null
                    ? valueStyle?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                    )
                    : valueStyle,
          ),
        ],
      ),
    );
  }

  Widget buildVectorRow(String label, DimensionalSpec? v) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: labelStyle),
          SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "\t x: ${v?.xCoordinate.toStringAsFixed(2) ?? '0.00'}",
                style: monoStyle,
              ),
              Text(
                "y: ${v?.yCoordinate.toStringAsFixed(2) ?? '0.00'}",
                style: monoStyle,
              ),
              Text(
                "z: ${v?.zCoordinate.toStringAsFixed(2) ?? '0.00'}",
                style: monoStyle,
              ),
            ],
          ),
        ],
      ),
    );
  }

  return Card(
    margin: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 3,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Last point",
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 19,
                ),
              ),
              Icon(vehicleIcon, color: Theme.of(context).colorScheme.primary),
            ],
          ),
          Divider(),
          buildRow("Timestamp", point?.timestamp.toString()),
          buildRow("Passed time", run.getFormattedDuration(live: true)),
          buildRow("Point number", run.runPoints.length.toString()),
          buildRow("Speed", "${point?.speed.toStringAsFixed(1) ?? '0.0'} km/h"),
          SizedBox(height: 4),
          Text("Location", style: labelStyle),
          SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("\t Latitude:", style: monoStyle),
              Expanded(
                child: Text(
                  point?.location.latitude.toStringAsFixed(6) ?? '--',
                  textAlign: TextAlign.right,
                  style: monoStyle,
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("\t Longitude:", style: monoStyle),
              Expanded(
                child: Text(
                  point?.location.longitude.toStringAsFixed(6) ?? '--',
                  textAlign: TextAlign.right,
                  style: monoStyle,
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          buildVectorRow("Vibration", point?.vibrationSpec),
          buildRow(
            "Vibration magnitude",
            point?.getVibMagnitude(),
            Theme.of(context).colorScheme.primary,
          ),
        ],
      ),
    ),
  );
}
