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
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/recording_foreground.dart';
import 'package:road_quality_tracker/models/label.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/widgets/add_tags_dialog.dart';
import 'package:road_quality_tracker/widgets/labeling_settings_dialog.dart';
import 'package:road_quality_tracker/widgets/labeling_controls_card.dart';
import 'package:road_quality_tracker/widgets/last_saved_point_card.dart';

import 'package:road_quality_tracker/widgets/session_header.dart';
import 'package:road_quality_tracker/widgets/sensor_preview.dart';

class LabelingPage extends StatefulWidget {
  final LabelingController labelingController;
  final FlutterBackgroundService backgroundService;

  const LabelingPage({
    super.key,
    required this.labelingController,
    required this.backgroundService,
  });

  @override
  State<LabelingPage> createState() => _LabelingPageState();
}

class _LabelingPageState extends State<LabelingPage> {
  // local mirrors of controller state (kept in sync via listeners)
  bool _labeling = false;
  bool _paused = false;
  bool _isLoading = false;
  bool _inputLocked = false;
  Timer? _inputLockTimer;

  RoadLabel? _current;
  DateTime? _lastActionTimestamp;
  LabeledPoint? _lastSavedPoint;
  int? _lastSavedPointNr;

  // settings defaults
  int _offsetMs = 350;
  int _minDtMs = 200;
  double _minMoveM = 1;

  int get _eraseSeconds => labelingController.eraseWindow.inSeconds;

  // class fields
  Run? _activeRun;
  late final LabelingController labelingController;
  late final FlutterBackgroundService backgroundService;

  // subscriptions to controller state
  VoidCallback? _sessionSub,
      _pauseSub,
      _currLabelSub,
      _lastActionListener,
      _lastSavedPointSub,
      _lastSavedPointNrSub;

  @override
  void initState() {
    super.initState();
    backgroundService = widget.backgroundService;
    labelingController = widget.labelingController;

    labelingController.init();
    labelingController.attachHistoryProvider(
      context.read<LabelingHistoryProvider>(),
    );
    subscribeToControllerState();
  }

  @override
  void dispose() {
    if (_sessionSub != null) {
      labelingController.sessionActive.removeListener(_sessionSub!);
      labelingController.isPaused.removeListener(_pauseSub!);
      labelingController.currentLabel.removeListener(_currLabelSub!);
      labelingController.lastActionTimestamp.removeListener(
        _lastActionListener!,
      );
      labelingController.lastSavedPoint.removeListener(_lastSavedPointSub!);
      labelingController.lastSavedPointIndex.removeListener(
        _lastSavedPointNrSub!,
      );
    }
    super.dispose();
  }

  void subscribeToControllerState() {
    _activeRun = labelingController.activeRun;
    _labeling = labelingController.sessionActive.value;
    _paused = labelingController.isPaused.value;
    _current = labelingController.currentLabel.value;
    _lastActionTimestamp = labelingController.lastActionTimestamp.value;
    _lastSavedPoint = labelingController.lastSavedPoint.value;
    _lastSavedPointNr = labelingController.lastSavedPointIndex.value;

    _sessionSub = () {
      if (!mounted) return;
      setState(() => _labeling = labelingController.sessionActive.value);
    };
    labelingController.sessionActive.addListener(_sessionSub!);
    _pauseSub = () {
      if (!mounted) return;
      setState(() => _paused = labelingController.isPaused.value);
    };
    labelingController.isPaused.addListener(_pauseSub!);
    _currLabelSub = () {
      if (!mounted) return;
      setState(() => _current = labelingController.currentLabel.value);
    };
    labelingController.currentLabel.addListener(_currLabelSub!);
    _lastActionListener = () {
      if (!mounted) return;
      setState(
        () =>
            _lastActionTimestamp = labelingController.lastActionTimestamp.value,
      );
    };
    labelingController.lastActionTimestamp.addListener(_lastActionListener!);
    _lastSavedPointSub = () {
      if (!mounted) return;
      setState(() => _lastSavedPoint = labelingController.lastSavedPoint.value);
    };
    labelingController.lastSavedPoint.addListener(_lastSavedPointSub!);
    _lastSavedPointNrSub = () {
      if (!mounted) return;
      setState(
        () => _lastSavedPointNr = labelingController.lastSavedPointIndex.value,
      );
    };
    labelingController.lastSavedPointIndex.addListener(_lastSavedPointNrSub!);
  }

  Future<void> _openSettingsAndStart() async {
    final result = await showDialog<LabelingSettings>(
      context: context,
      builder:
          (_) => LabelingSettingsDialog(
            initial: LabelingSettings(
              offsetMs: _offsetMs,
              eraseSeconds: _eraseSeconds,
              minDtMs: _minDtMs,
              minMoveM: _minMoveM,
            ),
          ),
    );

    if (result != null && mounted) {
      setState(() {
        _offsetMs = result.offsetMs;
        _minDtMs = result.minDtMs;
        _minMoveM = result.minMoveM;
      });
      labelingController.setParameters(
        offset: result.offsetMs,
        eraseWindow: result.eraseSeconds,
        minDt: result.minDtMs,
        minMoveMeters: result.minMoveM,
      );
      _startLabeling();
    }
  }

  Future<void> _startLabeling() async {
    setState(() => _isLoading = true);
    ForegroundStart? startup;
    try {
      startup = RecordingForeground.start(backgroundService);
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      final run = labelingController.startRun();
      startup.commit();

      setState(() {
        _activeRun = run;
        _labeling = true;
        _paused = false;
        _current = null;
        _lastActionTimestamp = null;
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
      startup?.cancel();
    }
  }

  Future<void> _stopLabeling() async {
    setState(() {
      _labeling = false;
      _paused = false;
    });

    if (_activeRun != null || labelingController.activeRun != null) {
      Run? completedRun = await labelingController.endRun();
      RecordingForeground.stopIfIdle(backgroundService);
      if (completedRun != null && mounted) {
        final scheme = Theme.of(context).colorScheme;
        final history = context.read<LabelingHistoryProvider>();
        final savedTags = await showAddTagsDialog(
          context,
          'Session',
          onSave: (tags) async {
            if (!mounted) return;
            await history.updateRun(completedRun, tags: tags);
          },
          saveButtonStyle: FilledButton.styleFrom(
            backgroundColor: scheme.tertiary,
            foregroundColor: scheme.onTertiary,
          ),
        );
        if (savedTags != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Saved! Check your labeling history.'),
              duration: const Duration(seconds: 1),
              backgroundColor: Theme.of(context).colorScheme.secondary,
            ),
          );
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _activeRun = null;
      _current = null;
      _lastActionTimestamp = null;
    });
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    labelingController.togglePause();
  }

  void _onPick(RoadLabel r) {
    if (!_labeling || _paused || _inputLocked) return;
    if (_current == r) return;

    switch (r) {
      case RoadLabel.good:
        HapticFeedback.lightImpact();
        break;
      case RoadLabel.medium:
        HapticFeedback.mediumImpact();
        break;
      case RoadLabel.bad:
        HapticFeedback.heavyImpact();
        break;
    }

    setState(() {
      _current = r;
    });
    labelingController.selectLabel(r);
  }

  void _undo() {
    if (!_labeling || _paused) return;
    final result = labelingController.undoLastChange();
    if (result == UndoResult.pothole) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Deleted last pothole.'),
          duration: const Duration(milliseconds: 600),
          backgroundColor: Theme.of(context).colorScheme.secondary,
        ),
      );
    } else if (result == UndoResult.label) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Undid last switch and deleted $_eraseSeconds s.'),
          duration: const Duration(milliseconds: 600),
          backgroundColor: Theme.of(context).colorScheme.secondary,
        ),
      );
    }
  }

  void _eraseRecentPoints() {
    if (!_labeling || _paused) return;
    labelingController.eraseLast(labelingController.eraseWindow);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Erased last $_eraseSeconds seconds'),
        duration: const Duration(milliseconds: 500),
        backgroundColor: Theme.of(context).colorScheme.secondary,
      ),
    );
  }

  void _addPothole() {
    if (!_labeling || _paused) return;
    final success = labelingController.addPotholeEvent();
    if (success) {
      _temporarilyLockInput(300);
      labelingController.holdOutput(const Duration(milliseconds: 500));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Added pothole with label = BAD.'),
          duration: const Duration(milliseconds: 700),
          backgroundColor: Theme.of(context).colorScheme.secondary,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pothole not saved. No recent GPS position.'),
        ),
      );
    }
  }

  void _temporarilyLockInput([int ms = 300]) {
    _inputLockTimer?.cancel();
    setState(() => _inputLocked = true);
    _inputLockTimer = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => _inputLocked = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final backgroundColor = scheme.surface;

    return ValueListenableBuilder<bool>(
      valueListenable: labelingController.isReady,
      builder: (context, isReady, _) {
        final endText = _labeling ? 'End session' : 'Start labeling';
        final endBg = _labeling ? scheme.secondary : scheme.tertiary;
        final endFg = _labeling ? scheme.onSecondary : scheme.onTertiary;
        return Stack(
          children: [
            Scaffold(
              backgroundColor: backgroundColor,
              body: Column(
                children: [
                  SafeArea(
                    bottom: false,
                    child: SessionHeader(
                      title:
                          _labeling
                              ? _paused
                                  ? 'Labeling is paused'
                                  : 'Labeling in progress'
                              : 'Start a session to begin labeling.',
                      titleColor: scheme.tertiary,
                      subtitle:
                          _labeling
                              ? _paused
                                  ? 'Tap resume or end session when you are ready…'
                                  : 'Tap a label when road quality changes…'
                              : 'Currently showing connected sensors…',
                    ),
                  ),

                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child:
                          _labeling
                              ? _buildActiveSession(scheme)
                              : Center(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    0,
                                  ),
                                  child: PreRunSensorCard(
                                    labelingController: labelingController,
                                  ),
                                ),
                              ),
                    ),
                  ),
                  SizedBox(height: 10),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                      child: Column(
                        children: [
                          if (_labeling)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ElevatedButton(
                                  onPressed:
                                      (_isLoading || !isReady)
                                          ? null
                                          : () => _stopLabeling(),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: endBg,
                                    foregroundColor: endFg,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 14,
                                    ),
                                    elevation: 3,
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(endText),
                                ),
                                const SizedBox(width: 24),
                                FilledButton.tonal(
                                  onPressed: _togglePause,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 14,
                                    ),
                                    elevation: 1,
                                    backgroundColor: scheme.tertiary.withAlpha(
                                      100,
                                    ),
                                    foregroundColor: scheme.onTertiary,
                                  ),
                                  child: Text(_paused ? 'Resume' : 'Pause'),
                                ),
                              ],
                            ),
                          if (!_labeling) ...[
                            ElevatedButton(
                              onPressed:
                                  (_isLoading || !isReady)
                                      ? null
                                      : () => _openSettingsAndStart(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: endBg,
                                foregroundColor: endFg,
                                textStyle:
                                    Theme.of(context).textTheme.titleMedium,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 16,
                                ),
                                elevation: 7,
                                shape: const StadiumBorder(),
                              ),
                              child: Text(endText),
                            ),
                            const SizedBox(height: 50),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (!isReady)
                                const Icon(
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
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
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

  Widget _buildActiveSession(ColorScheme scheme) {
    final enableUndo =
        _lastActionTimestamp == null
            ? false
            : DateTime.now().difference(_lastActionTimestamp!).inSeconds <=
                _eraseSeconds;
    final enableErase = _lastActionTimestamp != null;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 6),
          child: LastSavedPointCard(
            lastPoint: _lastSavedPoint,
            lastPointNr: _lastSavedPointNr,
          ),
        ),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: LabelingControlsCard(
              isEnabled: _labeling && !_paused && !_inputLocked,
              enableUndo: enableUndo,
              enableErase: enableErase,
              eraseSeconds: _eraseSeconds,
              onErase: _eraseRecentPoints,
              onUndo: _undo,
              onPothole: _addPothole,
              onPick: _onPick,
              currentLabel: _current,
              color: scheme.surfaceContainerLow,
              accentColor: scheme.tertiary,
            ),
          ),
        ),
      ],
    );
  }
}
