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

import '../config/log_storage_keys.dart';
import 'dart:async';
import 'dart:collection';
import 'package:hive/hive.dart';
import 'package:intl/intl.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';
import '../utils/app_log.dart';

class RunLogger {
  static const _component = 'RunReports';
  static const _log = AppLog(_component);

  static const _currentLogKey = 'lastRunLog';
  static const _runIdKey = 'runId';
  static const _heartbeatKey = 'lastHeartbeat';
  static const _lastPointTimeKey = 'lastPointTime';

  Box _liveBox;
  TrackingHistoryProvider? runHistory;

  DateTime? _lastPointTime;
  String? _runId;
  Queue<DateTime> _recentPoints = Queue();
  final List<String> _recentLogs = [];
  final List<String> _recentWarnings = [];

  Timer? _saveTimer;
  final int _saveIntervalSeconds = 17;
  final int _maxBufferedPoints = 15;

  Timer? _inactivityTimer;
  final Duration _inactivityCheckInterval = Duration(seconds: 10);

  String? _lastEventMessage;
  LogLevel _lastEventLevel = LogLevel.info;
  int _lastEventCount = 1;
  String? _lastEventTimestamp;

  String? _lastWarningMessage;
  int _lastWarningCount = 1;
  String? _lastWarningTimestamp;

  bool _hasShownBugPopupThisSession = false;
  final Set<Future<void>> _diagnosticChecks = {};

  /// Owns diagnostic work so storage shutdown can wait for its completion.
  Future<void> runDiagnosticCheck(Future<void> Function() check) async {
    final pending = Future<void>.sync(check);
    _diagnosticChecks.add(pending);
    try {
      await pending;
    } finally {
      _diagnosticChecks.remove(pending);
    }
  }

  /// Call after unmounting pages, before closing their shared storage.
  Future<void> waitForDiagnosticChecks() async {
    while (_diagnosticChecks.isNotEmpty) {
      await Future.wait(_diagnosticChecks.toList());
    }
  }

  bool get hasShownBugPopup => _hasShownBugPopupThisSession;

  void markBugPopupShown() {
    _hasShownBugPopupThisSession = true;
  }

  RunLogger._(this._liveBox, [this.runHistory]);

  static Future<RunLogger> create(TrackingHistoryProvider runHistory) async {
    final liveBox = await Hive.openBox(LogStorageKeys.currentBox);
    _log.debug('Opened run report storage.');
    final runLogger = RunLogger._(liveBox, runHistory);
    await runLogger.checkForSuddenShutdown();
    return runLogger;
  }

  bool get runIsActive => _lastPointTime != null;

  static String getTs({DateTime? now}) {
    now ??= DateTime.now();
    return DateFormat('yyyy-MM-dd – kk:mm:ss').format(now);
  }

  Future<void> startRunLog(String runId) async {
    await reloadLiveBox();
    if (_liveBox.get(_currentLogKey) != null) {
      await checkForSuddenShutdown();
    }

    await saveInitialRunLog(runId);

    _saveTimer = Timer.periodic(Duration(seconds: _saveIntervalSeconds), (_) {
      if (_recentPoints.isNotEmpty) {
        _saveRunLog();
      }
    });
    _inactivityTimer = Timer.periodic(_inactivityCheckInterval, (_) {
      checkForInactivity();
    });
  }

  Future<void> saveInitialRunLog(String runId) async {
    await reloadLiveBox();
    await cleanState();
    _runId = runId;
    await _liveBox.put(_runIdKey, runId);
    _lastPointTime = DateTime.now();
    await _liveBox.put(_heartbeatKey, _lastPointTime);
    _recentPoints.clear();
    _recentPoints.add(_lastPointTime!);

    RunLog currentRunLog = RunLog(runId: runId, startTime: _lastPointTime!);
    currentRunLog.fullLog.add(
      _formatReportEntry(
        LogLevel.info,
        'Run started ID: $runId',
        timestamp: getTs(),
      ),
    );
    currentRunLog.recentPoints = (_recentPoints.toList());
    await _liveBox.put(_currentLogKey, currentRunLog);
    _log.info('Run report started.');
    _recentLogs.clear();
    _recentWarnings.clear();
  }

  Future<void> endRun() async {
    await reloadLiveBox();
    RunLog log = _liveBox.get(_currentLogKey);
    final endTime = DateTime.now();
    final duration = endTime.difference(log.startTime);
    logEvent('Run ended ID: $_runId | Duration: $duration', ts: endTime);
    _log.info('Run report ended after ${duration.inSeconds} seconds.');
    await _saveRunLog(endTime: endTime);
    await finishUpRun();
  }

  Future<void> finishUpRun() async {
    await reloadLiveBox();
    final bugReportBox = await Hive.openBox(LogStorageKeys.bugReportsBox);
    RunLog log = _liveBox.get(_currentLogKey);
    if (log.warnings.isNotEmpty) {
      await _liveBox.put(_currentLogKey, null);
      await bugReportBox.add(log);
      _log.info('Saved run report with warnings.');
    } else {
      await _liveBox.put(_currentLogKey, null);
      await _liveBox.put(LogStorageKeys.lastNormalRun, log);
      _log.debug('Saved last normal run report.');
    }
    await bugReportBox.close();
    await cleanState();
  }

  Future<void> cleanState() async {
    await reloadLiveBox();
    _saveTimer?.cancel();
    _saveTimer = null;
    _inactivityTimer?.cancel();
    _inactivityTimer = null;

    await _liveBox.delete(_heartbeatKey);

    _recentPoints.clear();
    _recentLogs.clear();
    _recentWarnings.clear();
    _runId = null;
    _lastPointTime = null;

    _lastEventMessage = null;
    _lastEventCount = 1;
    _lastEventTimestamp = null;

    _lastWarningMessage = null;
    _lastWarningCount = 1;
    _lastWarningTimestamp = null;

    await _liveBox.put(_currentLogKey, null);
    await _liveBox.put(_lastPointTimeKey, null);
    await _liveBox.put(_runIdKey, null);
    await _liveBox.compact();
    await reloadLiveBox();
  }

  Future<void> checkForSuddenShutdown({Run? run}) async {
    await reloadLiveBox();
    final lastLog = _liveBox.get(_currentLogKey);
    if (lastLog == null || lastLog.endTime != null) {
      return;
    }

    final reportEnd = _restoreInterruptedRun(lastLog);
    final Duration duration = reportEnd.difference(lastLog.startTime);
    // The run and report are saved independently, so their last points can differ.
    run?.setEndTime(fallback: reportEnd);
    Run? measuredRun = run;
    if (runHistory != null) {
      // Use the ID from the interrupted log to update the saved run.
      measuredRun = runHistory?.getRunById(_runId!);
      measuredRun?.setEndTime(fallback: reportEnd);
      await measuredRun?.save();
    }
    if (measuredRun != null) await checkPointDensity(measuredRun);
    logWarning(
      "[SUDDEN SHUTDOWN] ID: $_runId | Duration: ${duration.inMinutes}min",
    );
    final recentPointsMessage = "[RECENT POINTS] ${_formatRecentPoints()}";
    logEvent(recentPointsMessage);
    _log.warning('Recovering an interrupted run report.');
    await _saveRunLog(endTime: reportEnd);
    await finishUpRun();
  }

  void checkForInactivity({Duration timeout = const Duration(seconds: 20)}) {
    if (!runIsActive) return;
    final now = DateTime.now();
    final timeDiff = now.difference(_lastPointTime!);
    if (_lastPointTime != null && timeDiff > timeout) {
      final dateForm = DateFormat('yyyy-MM-dd – kk:mm:ss');
      final warning =
          "[NO POINTS RECORDED] since ${dateForm.format(_lastPointTime!)}";
      logWarning(warning);
      final recentPointsMessage = "[RECENT POINTS] ${_formatRecentPoints()}";
      logEvent(recentPointsMessage);
      _log.warning('No point recorded for ${timeDiff.inSeconds} seconds.');
      _saveRunLog();
    }
  }

  Future<void> checkPointDensity(Run run) async {
    final elapsed = run.endTime!.difference(run.startTime);
    if (elapsed <= const Duration(seconds: 20)) return;

    const allowedOverrun = 0.20;
    final expectedIntervalMs = RunTracker.samplingIntervalMs;
    final pointCount = run.runPoints.length;
    final averageIntervalMs = elapsed.inMilliseconds / pointCount;
    if (averageIntervalMs > expectedIntervalMs * (1 + allowedOverrun)) {
      final warning =
          "[LOW POINT COUNT] Less points measured than supposed to! Pointnumber: $pointCount, "
          "Runtime: ${elapsed.inSeconds}s, supposedTact: min. 1 point every ${expectedIntervalMs}ms, actualTact: ${averageIntervalMs}ms!";
      logWarning(warning);
      _log.warning('Run point count was below the expected density.');
      await _saveRunLog();
    } else {
      final info =
          "[POINT COUNT] Point density looks fine. Pointnumber: $pointCount, "
          "Runtime: ${elapsed.inSeconds}s, supposedTact: ${expectedIntervalMs}ms, actualTact ${averageIntervalMs}ms.";
      logEvent(info);
      await _saveRunLog();
    }
  }

  void logPoint(DateTime timestamp) {
    _lastPointTime = timestamp;
    _recentPoints.add(timestamp);

    if (_recentPoints.length > _maxBufferedPoints) {
      _recentPoints.removeFirst();
    }
  }

  String _formatReportEntry(
    LogLevel level,
    String message, {
    required String timestamp,
    int count = 1,
  }) {
    final entry = formatLogMessage(level, _component, message);
    final repeatSuffix = count > 1 ? ' - [${count}x]' : '';
    return '[$timestamp] - $entry$repeatSuffix';
  }

  void logEvent(String message, {DateTime? ts}) {
    if (!runIsActive) return;

    _recordEvent(LogLevel.info, message, getTs(now: ts));
  }

  void _recordEvent(LogLevel level, String message, String timestamp) {
    if (_lastEventMessage == message && _lastEventLevel == level) {
      _lastEventCount++;
      _lastEventTimestamp = timestamp;
      return;
    }

    final previousMessage = _lastEventMessage;
    if (previousMessage != null) {
      _recentLogs.add(
        _formatReportEntry(
          _lastEventLevel,
          previousMessage,
          timestamp: _lastEventTimestamp!,
          count: _lastEventCount,
        ),
      );
    }
    _lastEventMessage = message;
    _lastEventLevel = level;
    _lastEventCount = 1;
    _lastEventTimestamp = timestamp;
  }

  void logWarning(String message, {DateTime? ts}) {
    if (!runIsActive) return;

    final timestamp = getTs(now: ts ?? DateTime.now());

    if (_lastWarningMessage == message) {
      _lastWarningCount++;
      _lastWarningTimestamp = timestamp;
      return;
    }

    final previousMessage = _lastWarningMessage;
    if (previousMessage != null) {
      _recentWarnings.add(
        _formatReportEntry(
          LogLevel.warning,
          previousMessage,
          timestamp: _lastWarningTimestamp!,
          count: _lastWarningCount,
        ),
      );
    }

    _recordEvent(LogLevel.warning, message, timestamp);

    _lastWarningMessage = message;
    _lastWarningCount = 1;
    _lastWarningTimestamp = timestamp;
  }

  Future<void> _saveRunLog({DateTime? endTime}) async {
    await reloadLiveBox();
    final currentRunLog = _liveBox.get(_currentLogKey) as RunLog?;
    if (currentRunLog != null) {
      _flushLastRepeatingLog(currentRunLog);
      _flushLastRepeatingWarning(currentRunLog);

      currentRunLog.fullLog.addAll(_recentLogs);
      currentRunLog.warnings.addAll(_recentWarnings);
      currentRunLog.recentPoints = _recentPoints.toList();

      _recentLogs.clear();
      _recentWarnings.clear();

      if (endTime != null) {
        currentRunLog.endTime = endTime;
      }

      await _liveBox.put(_currentLogKey, currentRunLog);
      await _liveBox.put(_heartbeatKey, DateTime.now());
    }
  }

  void _flushLastRepeatingLog(RunLog log) {
    final message = _lastEventMessage;
    if (message == null) return;

    final formattedLog = _formatReportEntry(
      _lastEventLevel,
      message,
      timestamp: getTs(),
      count: _lastEventCount,
    );

    if (!_recentLogs.contains(formattedLog)) {
      _recentLogs.add(formattedLog);
    }

    final firstInLine = _recentLogs.first.split(' - ')[1];
    if (log.fullLog.isNotEmpty && log.fullLog.last.contains(firstInLine)) {
      log.fullLog.removeLast();
    }
  }

  void _flushLastRepeatingWarning(RunLog log) {
    final message = _lastWarningMessage;
    if (message == null) return;

    final formattedWarning = _formatReportEntry(
      LogLevel.warning,
      message,
      timestamp: getTs(),
      count: _lastWarningCount,
    );

    _recentWarnings.add(formattedWarning);

    final firstInLine = _recentWarnings.first.split(' - ')[1];
    if (log.warnings.isNotEmpty && log.warnings.last.contains(firstInLine)) {
      log.warnings.removeLast();
    }
  }

  String? _formatRecentPoints() {
    if (_recentPoints.isEmpty) return null;

    final timeFormat = DateFormat('kk:mm:ss');
    final times = _recentPoints.map(timeFormat.format).join(', ');
    return "Last ${_recentPoints.length} points: $times";
  }

  /// Restores the logger state and returns the end time of the diagnostic report.
  DateTime _restoreInterruptedRun(RunLog log) {
    _runId = log.runId;
    final endTime = log.recentPoints.lastOrNull ?? log.startTime;
    _lastPointTime = endTime;
    _recentPoints = Queue<DateTime>.from(log.recentPoints);
    _recentLogs.clear();
    _recentWarnings.clear();
    return endTime;
  }

  void dispose() {
    _saveTimer?.cancel();
    _inactivityTimer?.cancel();
  }

  Future<Box> reloadLiveBox() async {
    _liveBox = await Hive.openBox(LogStorageKeys.currentBox);
    return _liveBox;
  }

  Future<RunLog?> getMostRecentUnreviewedLog() async {
    final bugBox =
        Hive.isBoxOpen(LogStorageKeys.bugReportsBox)
            ? Hive.box(LogStorageKeys.bugReportsBox)
            : await Hive.openBox(LogStorageKeys.bugReportsBox);

    final log = bugBox.values.cast<RunLog>().lastOrNull;
    if (log != null && !log.reviewed) {
      return log;
    }
    return null;
  }
}
