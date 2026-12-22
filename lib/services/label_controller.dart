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
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:location/location.dart';

import '../models/run.dart';
import '../models/location_spec.dart';
import '../models/label.dart';
import 'run_history_provider.dart';
import '../utils/app_log.dart';

enum UndoResult { none, pothole, label }

class LabelingController {
  static const _log = AppLog('Labeling');
  // The shared GPS service can also run at the tracker's one-second interval.
  static const _potholeTolerance = Duration(seconds: 1);

  Duration offset; // apply current label to points older than this
  Duration eraseWindow; // used by undo
  Duration minDt; // min time between accepted samples
  double minMoveMeters;

  // > State
  final ValueNotifier<bool> sessionActive = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> activeRunId = ValueNotifier(null);

  final ValueNotifier<bool> isPaused = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isReady = ValueNotifier<bool>(false);
  final ValueNotifier<LocationSpec?> currentRawLocation = ValueNotifier(null);
  final ValueNotifier<RoadLabel?> currentLabel = ValueNotifier<RoadLabel?>(
    null,
  );
  final ValueNotifier<DateTime?> lastActionTimestamp = ValueNotifier<DateTime?>(
    null,
  );
  final ValueNotifier<LabeledPoint?> lastSavedPoint =
      ValueNotifier<LabeledPoint?>(null);
  final ValueNotifier<int?> lastSavedPointIndex = ValueNotifier<int?>(null);

  bool _initialized = false;
  bool _disposed = false;

  Run? activeRun; // RunType.labeling
  bool _paused = false;
  bool _inUndo = false;
  bool _inErase = false;
  bool _inPothole = false;
  bool _lastActionWasPothole = false;
  DateTime? _uiHoldUntil;

  // > Buffers / logs
  RoadLabel? _current;
  final _events = <LabelEvent>[];
  final _buffer = Queue<GpsPoint>(); // raw GPS points awaiting offset cutoff
  final _labeledOut = <LabeledPoint>[]; // for undo/erase window

  // > GPS service
  final Location _locationService = Location();
  StreamSubscription<LocationData>? _locationSub;

  // > Throttling bookkeeping
  GpsPoint? _lastRawPoint;
  GpsPoint? _lastAcceptedPoint;

  // > Periodic persistence
  Timer? _saveTimer;
  LabelingHistoryProvider? _labelingHistory;

  // > Getters
  bool get runIsActive => activeRun != null;
  RoadLabel? get current => _current;
  bool get paused => _paused;
  List<LabelEvent> get events => List.unmodifiable(_events);
  List<LabeledPoint> get recentLabeled => List.unmodifiable(_labeledOut);

  LabelingController({
    this.offset = const Duration(milliseconds: 350),
    this.eraseWindow = const Duration(seconds: 5),
    this.minDt = const Duration(milliseconds: 200),
    this.minMoveMeters = 1,
    LabelingHistoryProvider? labelingHistory,
  }) {
    _labelingHistory = labelingHistory;
  }

  void attachHistoryProvider(LabelingHistoryProvider history) {
    _labelingHistory = history;
  }

  // > Lifecycle
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _locationSub?.cancel();
    _saveTimer?.cancel();
  }

  Future<void> init() async {
    if (_disposed || _initialized) return;
    _initialized = true;
    try {
      await _startLocationWatch();
    } catch (_) {
      _initialized = false;
      rethrow;
    }
  }

  // > Session control
  Run startRun() {
    _log.info('Labeling session started.');
    _resetSessionState();
    _resetPublicNotifiers(isActive: true);

    final run = Run.createLabeling(DateTime.now());
    activeRun = run;
    activeRunId.value = activeRun?.id;
    unawaited(_labelingHistory?.saveRecordingSnapshot(run));

    sessionActive.value = true;
    isPaused.value = false;
    currentLabel.value = null;
    lastActionTimestamp.value = null;

    _saveTimer?.cancel();
    _saveTimer = Timer.periodic(const Duration(seconds: 13), (_) {
      if (activeRun != null) {
        activeRun!.setEndTime();
        unawaited(_labelingHistory?.saveRecordingSnapshot(activeRun!));
        _log.debug('Queued labeling session for local storage.');
      }
    });
    return run;
  }

  Future<Run?> endRun() async {
    _log.info('Ending labeling session.');
    if (activeRun == null) return null;

    _flushReady(forceAll: true);
    activeRun!.setEndTime();
    unawaited(_labelingHistory?.saveRecordingSnapshot(activeRun!));

    _saveTimer?.cancel();
    _saveTimer = null;

    final completed = activeRun;
    activeRun = null;
    activeRunId.value = null;

    _resetSessionState();
    _resetPublicNotifiers(isActive: false);
    return completed;
  }

  void togglePause() {
    _log.info('Toggled labeling pause.');
    _paused = !_paused;
    isPaused.value = _paused;
  }

  void _resetSessionState() {
    _paused = false;
    _current = null;
    _events.clear();
    _buffer.clear();
    _labeledOut.clear();
    _lastAcceptedPoint = null;
    _uiHoldUntil = null;
  }

  void holdOutput(Duration d) {
    final until = DateTime.now().add(d);
    _uiHoldUntil =
        (_uiHoldUntil == null || _uiHoldUntil!.isBefore(until))
            ? until
            : _uiHoldUntil;
  }

  /// Resets the values shown on screen when a session starts or ends.
  void _resetPublicNotifiers({required bool isActive}) {
    sessionActive.value = isActive;
    isPaused.value = false;
    currentLabel.value = null;
    lastActionTimestamp.value = null;
    lastSavedPoint.value = null;
    lastSavedPointIndex.value = null;
  }

  // > Parameters
  void setParameters({
    int? offset,
    int? eraseWindow,
    int? minDt,
    double? minMoveMeters,
  }) {
    _log.debug('Applying labeling parameters.');
    if (offset != null) this.offset = Duration(milliseconds: offset);
    if (eraseWindow != null) this.eraseWindow = Duration(seconds: eraseWindow);
    if (minDt != null) this.minDt = Duration(milliseconds: minDt);
    if (minMoveMeters != null) this.minMoveMeters = minMoveMeters;

    _locationService.changeSettings(
      interval: this.minDt.inMilliseconds,
      accuracy: LocationAccuracy.navigation,
      distanceFilter: this.minMoveMeters,
      pausesLocationUpdatesAutomatically: false,
    );
  }

  // UI actions (delegated from page)
  void selectLabel(RoadLabel newLabel) {
    if (newLabel == _current) return;
    _log.debug('Road label changed to ${newLabel.key}.');
    final event = LabelEvent(tClient: DateTime.now(), label: newLabel);
    // A GPS gap must not extend the passenger's reaction window.
    _flushReady(labelChange: event.tClient);
    _current = newLabel;
    _events.add(event);

    currentLabel.value = newLabel;
    lastActionTimestamp.value = event.tClient;

    final run = activeRun;
    if (run != null) {
      run.addLabelEvent(event);
      _lastActionWasPothole = false;
    }
  }

  /// Records a single bad point without changing the selected label.
  /// Returns false if there is no active session or no recent position is available.
  bool addPotholeEvent() {
    if (!runIsActive) return false;

    _inPothole = true;
    try {
      final tapTime = DateTime.now();
      final ts = tapTime.subtract(offset);

      // Keep the timestamp of a matching GPS sample. For a fallback position,
      // use the tap time adjusted by the reaction offset.
      final fromBuffer = _pickAtOrBefore(
        ts,
        tolerance: offset < _potholeTolerance ? offset : _potholeTolerance,
      );
      final sample = fromBuffer ?? _lastAcceptedPoint ?? _lastRawPoint;
      if (sample == null ||
          sample.timestamp.isAfter(tapTime) ||
          sample.timestamp.difference(ts).abs() > _potholeTolerance) {
        _log.warning(
          'Pothole skipped because no recent position is available.',
        );
        return false;
      }

      final pointTs = fromBuffer?.timestamp ?? ts;
      final labeled = LabeledPoint(
        timestamp: pointTs,
        location: sample.location.copy(),
        label: RoadLabel.bad,
        isPothole: true,
      );

      // Remove the sample so the next flush cannot label it a second time.
      if (fromBuffer != null) _buffer.remove(fromBuffer);

      _labeledOut.add(labeled);
      final run = activeRun!;
      _appendLabeledPoint(run, labeled);

      // Make Undo available as soon as the pothole is recorded.
      lastActionTimestamp.value = tapTime;
      _lastActionWasPothole = true;

      _log.debug('Added pothole point.');
      return true;
    } finally {
      _inPothole = false;
    }
  }

  UndoResult undoLastChange() {
    if (_lastActionWasPothole) {
      return undoPothole();
    }
    if (_events.isEmpty) return UndoResult.none;
    return undoLastLabelChange();
  }

  UndoResult undoPothole() {
    _inUndo = true;
    try {
      // find the last pothole point
      for (int i = _labeledOut.length - 1; i >= 0; i--) {
        if (_labeledOut[i].isPothole) {
          final removed = _labeledOut.removeAt(i);
          final run = activeRun;
          if (run != null) {
            _removeLastMatchingLabeledPoint(
              run,
              (point) =>
                  point.timestamp == removed.timestamp && point.isPothole,
            );

            _refreshLastSavedPoint(run);
          }

          _lastActionWasPothole = false;
          _log.debug('Undid pothole point.');
          return UndoResult.pothole;
        }
      }
      _lastActionWasPothole = false;
      return UndoResult.none;
    } finally {
      _inUndo = false;
    }
  }

  UndoResult undoLastLabelChange() {
    _inUndo = true;
    try {
      var lastEvent = _events.removeLast();
      _current = _events.isNotEmpty ? _events.last.label : null;
      currentLabel.value = _events.isNotEmpty ? _events.last.label : null;
      lastActionTimestamp.value =
          _events.isNotEmpty ? _events.last.tClient : null;

      final run = activeRun;
      if (run != null && run.labelEvents.isNotEmpty) {
        run.labelEvents.removeLast();
      }

      final eraseFrom = DateTime.now().subtract(eraseWindow + offset + offset);
      while (_labeledOut.isNotEmpty &&
          _labeledOut.last.timestamp.isAfter(eraseFrom) &&
          _labeledOut.last.label.key == lastEvent.label.key &&
          !_labeledOut.last.isPothole) {
        final removed = _labeledOut.removeLast();
        if (run != null && run.labeledPoints.isNotEmpty) {
          _removeLastMatchingLabeledPoint(
            run,
            (point) =>
                point.timestamp == removed.timestamp &&
                point.label.key == lastEvent.label.key &&
                !point.isPothole,
          );
        }
      }

      _refreshLastSavedPoint(run);

      _log.debug('Undid last label change.');
      return UndoResult.label;
    } finally {
      _inUndo = false;
    }
  }

  void eraseLast(Duration d) {
    _inErase = true;
    try {
      final eraseFrom = DateTime.now().subtract(d);
      var counter = 0;
      final run = activeRun;
      while (_labeledOut.isNotEmpty &&
          _labeledOut.last.timestamp.isAfter(eraseFrom)) {
        counter += 1;
        final ts = _labeledOut.removeLast().timestamp;
        if (run != null) {
          _removeLastMatchingLabeledPoint(
            run,
            (point) => point.timestamp == ts,
          );
        }
      }
      _refreshLastSavedPoint(run);
      currentLabel.value = _current;
      _log.debug(
        'Erased $counter points from the last ${d.inSeconds} seconds.',
      );
    } finally {
      _inErase = false;
    }
  }

  /// Removes only the newest run point satisfying the caller's match rule.
  void _removeLastMatchingLabeledPoint(
    Run run,
    bool Function(LabeledPoint) matches,
  ) {
    for (int i = run.labeledPoints.length - 1; i >= 0; i--) {
      if (matches(run.labeledPoints[i])) {
        run.labeledPoints.removeAt(i);
        break;
      }
    }
  }

  /// Appends a point before publishing the point and its one-based count.
  void _appendLabeledPoint(Run run, LabeledPoint labeled) {
    run.addLabeledPoint(labeled);
    lastSavedPoint.value = labeled;
    lastSavedPointIndex.value = run.labeledPoints.length;
  }

  /// Refreshes the displayed point and count after points are removed.
  void _refreshLastSavedPoint(Run? run) {
    if (run != null && run.labeledPoints.isNotEmpty) {
      lastSavedPoint.value = run.labeledPoints.last;
      lastSavedPointIndex.value = run.labeledPoints.length;
    } else {
      lastSavedPoint.value = null;
      lastSavedPointIndex.value = null;
    }
  }

  // > GPS processing
  Future<void> _startLocationWatch() async {
    bool serviceEnabled = await _locationService.serviceEnabled();
    if (_disposed) return;
    if (!serviceEnabled) {
      serviceEnabled = await _locationService.requestService();
      if (_disposed) return;
      if (!serviceEnabled) return; // leave isReady=false
    }

    PermissionStatus permissionGranted = await _locationService.hasPermission();
    if (_disposed) return;
    if (permissionGranted != PermissionStatus.granted) {
      permissionGranted = await _locationService.requestPermission();
      if (_disposed) return;
      if (permissionGranted != PermissionStatus.granted) return;
    }

    _locationService.changeSettings(
      interval: minDt.inMilliseconds,
      accuracy: LocationAccuracy.navigation,
      distanceFilter: minMoveMeters,
      pausesLocationUpdatesAutomatically: false,
    );

    await _locationSub?.cancel();
    _locationSub = _locationService.onLocationChanged.listen((locationData) {
      _onLocation(locationData);
    });
  }

  void _onLocation(LocationData locationData) {
    if (_disposed) return;
    if (locationData.latitude == null || locationData.longitude == null) return;
    final location = LocationSpec(
      latitude: locationData.latitude!,
      longitude: locationData.longitude!,
    );
    currentRawLocation.value = location;
    if (!isReady.value) {
      _log.info('First location received. Labeling is ready.');
      isReady.value = true;
    }
    final gpsPoint = GpsPoint(
      timestamp: DateTime.now(),
      location: location,
      speed: (locationData.speed != null) ? (locationData.speed! * 3.6) : null,
    );
    onGpsPoint(gpsPoint, accuracyM: locationData.accuracy);
  }

  void onGpsPoint(GpsPoint gpsPoint, {double? accuracyM}) {
    if (_paused) return;
    _lastRawPoint = gpsPoint;
    if (!gpsPointIsValid(gpsPoint)) return;

    _lastAcceptedPoint = gpsPoint;
    if (runIsActive) {
      _buffer.addLast(gpsPoint);
      _flushReady();
    }
  }

  /// Reports whether to defer a flush to keep the pothole visible on screen.
  /// Rating changes and session end bypass this delay.
  bool checkUiHold({bool forceAll = false}) {
    if (!forceAll &&
        _uiHoldUntil != null &&
        DateTime.now().isBefore(_uiHoldUntil!)) {
      return true;
    }
    if (_uiHoldUntil != null && DateTime.now().isAfter(_uiHoldUntil!)) {
      _uiHoldUntil = null;
    }
    return false;
  }

  /// Applies the current label to points older than the reaction offset.
  /// At session end, [forceAll] includes the remaining points if a label is set.
  void _flushReady({bool forceAll = false, DateTime? labelChange}) {
    if (_inUndo || _inErase || _inPothole) return;
    if (labelChange == null && checkUiHold(forceAll: forceAll)) return;

    final cutoff = (labelChange ?? DateTime.now()).subtract(offset);

    // Keep recent samples in case the first label arrives within the offset.
    if (_current == null) {
      while (_buffer.isNotEmpty && (_buffer.first.timestamp.isBefore(cutoff))) {
        _buffer.removeFirst();
      }
      return;
    }

    while (_buffer.isNotEmpty &&
        (forceAll || _buffer.first.timestamp.isBefore(cutoff))) {
      final x = _buffer.removeFirst();
      final labeled = LabeledPoint(
        timestamp: x.timestamp,
        location: x.location.copy(),
        label: _current!,
        isPothole: false,
      );

      _labeledOut.add(labeled);
      final run = activeRun;
      if (run != null) {
        _appendLabeledPoint(run, labeled);
      }
    }
  }

  // > Utils
  /// Requires at least [minDt] between points. After twice that interval,
  /// the distance threshold no longer applies.
  bool gpsPointIsValid(GpsPoint gpsPoint) {
    final previous = _lastAcceptedPoint;
    if (previous == null) return true;

    final dt = gpsPoint.timestamp.difference(previous.timestamp);
    if (dt < minDt) {
      return false;
    }

    final move = _haversineMeters(
      previous.location.latitude,
      previous.location.longitude,
      gpsPoint.location.latitude,
      gpsPoint.location.longitude,
    );
    if (move < minMoveMeters && dt < minDt * 2) {
      return false;
    }

    return true;
  }

  /// Finds the latest sample from [targetTs] minus [tolerance] through [targetTs].
  GpsPoint? _pickAtOrBefore(DateTime targetTs, {required Duration tolerance}) {
    final windowStart = targetTs.subtract(tolerance);
    for (final p in _buffer.toList().reversed) {
      if (p.timestamp.isAfter(targetTs)) continue;
      if (p.timestamp.isBefore(windowStart)) break;
      return p;
    }
    return null;
  }

  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const R = 6371000.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  static double _deg2rad(double d) => d * math.pi / 180.0;
}
