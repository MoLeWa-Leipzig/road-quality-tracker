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
import 'package:location/location.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vector_math/vector_math_64.dart' as vm;
import 'dart:math';
import 'dart:async';
import '../models/run.dart';
import '../models/run_point.dart';
import '../models/location_spec.dart';
import '../models/dimension_spec.dart';
import '../models/sensor_snapshot.dart';
import '../services/rotation_vector_stream.dart';
import '../utils/app_log.dart';

class RunTracker {
  static const _log = AppLog('Tracking');

  // The requested GPS interval also sets the maximum age of sensor readings.
  static int samplingIntervalMs = 1000;
  final minSpeedThreshold = 1.0; // km/h
  Timer? _saveTimer;
  late final _firstMeasurements = Completer<void>();
  Future<void>? _initialization;
  bool _disposed = false;

  late RunLogger _logger;
  late TrackingHistoryProvider _history;

  bool _addingPoint = false;

  Run? activeRun;

  final ValueNotifier<bool> isReady = ValueNotifier<bool>(false);

  static final ValueNotifier<bool> runIsActive = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> activeRunId = ValueNotifier(null);

  final ValueNotifier<RunPoint?> lastPoint = ValueNotifier(null);
  final ValueNotifier<LocationSpec?> currentRawLocation = ValueNotifier(null);
  final ValueNotifier<double?> currentRawSpeed = ValueNotifier(null);
  final ValueNotifier<List<AccelerometerEvent>> currentRawVibration =
      ValueNotifier([]);

  SensorSnapshot<LocationSpec> _currentLocation = SensorSnapshot();
  SensorSnapshot<double?> _speed = SensorSnapshot();
  SensorSnapshot<DimensionalSpec> _vibration = SensorSnapshot();
  SensorSnapshot<double?> _vibrationMagPeak = SensorSnapshot();

  vm.Matrix3 _rotationMatrix = vm.Matrix3.identity();

  final Location _locationService = Location();
  StreamSubscription<LocationData>? _locationSubscription;
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  StreamSubscription<List<double>>? _rotationSub;

  RunTracker._();

  static RunTracker create(RunLogger runLogger) {
    final tracker = RunTracker._();
    tracker._logger = runLogger;
    return tracker;
  }

  Future<void> init() {
    if (_disposed) return Future.value();
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _startLocationWatch();
      if (_disposed) return;
      subscribeToSensors();
      await waitForDataPoints();
    } catch (_) {
      _locationSubscription?.cancel();
      _accelerometerSubscription?.cancel();
      _rotationSub?.cancel();
      _locationSubscription = null;
      _accelerometerSubscription = null;
      _rotationSub = null;
      _initialization = null;
      rethrow;
    }
  }

  /// Limit the startup wait without discarding late sensor readings.
  Future<void> waitForDataPoints() {
    return _firstMeasurements.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        const msg = 'Sensor readiness timed out.';
        _logger.logEvent(msg);
        _log.warning(msg);
      },
    );
  }

  void _checkReadiness() {
    if (_firstMeasurements.isCompleted ||
        _currentLocation.value == null ||
        _speed.value == null ||
        _vibration.value == null) {
      return;
    }

    const msg = 'All sensors ready';
    _logger.logEvent(msg);
    _log.info(msg);
    _firstMeasurements.complete();
    isReady.value = true;
  }

  void subscribeToSensors() {
    if (_disposed || _accelerometerSubscription != null) return;
    const msg = 'Subscribing to sensors.';
    _logger.logEvent(msg);
    _log.debug(msg);
    _accelerometerSubscription = accelerometerEventStream().listen((event) {
      if (_disposed) return;
      currentRawVibration.value = [event];
      onVibrationEvent(event);
    });
    _rotationSub = RotationVectorStream.stream.listen((values) {
      if (!_disposed && values.length >= 4) {
        onQuaternionEvent(values);
      }
    });
  }

  Future<void> _startLocationWatch() async {
    bool serviceEnabled = await _locationService.serviceEnabled();
    if (_disposed) return;
    if (!serviceEnabled) {
      serviceEnabled = await _locationService.requestService();
      if (_disposed) return;
      if (!serviceEnabled) {
        const msg = 'Could not enable location services.';
        _logger.logWarning(msg);
        throw (msg);
      }
    }
    PermissionStatus permissionGranted = await _locationService.hasPermission();
    if (_disposed) return;
    if (permissionGranted != PermissionStatus.granted) {
      const msg = 'Location permission has not been granted.';
      _logger.logWarning(msg);
      throw (msg);
    }

    if (serviceEnabled && (permissionGranted == PermissionStatus.granted)) {
      _locationService.changeSettings(
        interval: samplingIntervalMs,
        accuracy: LocationAccuracy.navigation,
        pausesLocationUpdatesAutomatically: false,
      );

      _locationSubscription = _locationService.onLocationChanged.listen((
        locationData,
      ) {
        Future.microtask(() => onNewLocationPoint(locationData));
      });
    }
  }

  void onNewLocationPoint(LocationData locationData) {
    if (_disposed) return;
    if (!saveNewLocation(locationData)) {
      // Speed and position belong to the same GPS fix.
      _speed = _speed.clear();
      currentRawSpeed.value = null;
      return;
    }
    saveNewSpeed(locationData);
    _checkReadiness();
    if (runIsActive.value) {
      addNewPointThrottled();
    }
  }

  bool saveNewLocation(LocationData locationData) {
    if (locationData.latitude == null || locationData.longitude == null) {
      _currentLocation = _currentLocation.clear();
      currentRawLocation.value = null;
      return false;
    }

    final loc = LocationSpec(
      latitude: locationData.latitude!,
      longitude: locationData.longitude!,
    );

    _currentLocation = _currentLocation.update(loc);
    currentRawLocation.value = loc;
    return true;
  }

  bool saveNewSpeed(LocationData locationData) {
    if (locationData.speed == null) {
      _speed = _speed.update(0.0);
      currentRawSpeed.value = null;
      return false;
    }

    final newSpeed = _calculateSpeedKmh(locationData.speed!);
    _speed = _speed.update(newSpeed);
    currentRawSpeed.value = newSpeed;
    return true;
  }

  /// Converts to km/h, applies the low-speed threshold, then smooths the value.
  double _calculateSpeedKmh(double speedMetersPerSecond) {
    final rawSpeed = speedMetersPerSecond * 3.6;
    final cleanedSpeed = rawSpeed < minSpeedThreshold ? 0.0 : rawSpeed;

    return _speed.value != null
        ? 0.1 * _speed.value! + 0.9 * cleanedSpeed
        : cleanedSpeed;
  }

  void addNewPointThrottled() {
    if (_addingPoint) {
      const msg = 'Skipped point while the previous point was being recorded.';
      _log.debug(msg);
      _logger.logWarning(msg);
      return;
    }

    _addingPoint = true;
    try {
      final point = addNewPoint();
      if (point == null || activeRun == null) return;
      _logger.logPoint(point.timestamp);
      _logger.logEvent('Added new point to the Run.');
    } finally {
      _addingPoint = false;
    }
  }

  RunPoint? addNewPoint() {
    final now = DateTime.now();
    if (!hasAllMeasurementsNeeded(now)) return null;

    final point = RunPoint(
      timestamp: now,
      location: _currentLocation.value!,
      vibrationSpec: _vibration.value!,
      speed: _speed.value!,
      vibMagnitude: _vibrationMagPeak.value!,
    );

    activeRun?.addTrackedPoint(point);
    lastPoint.value = point;
    clearSensorSnapshots();
    return point;
  }

  /// Reads the current tracking interval whenever a freshness window is needed.
  Duration get _measurementMaxAge => Duration(milliseconds: samplingIntervalMs);

  bool hasAllMeasurementsNeeded(DateTime now) {
    final threshold = _measurementMaxAge;
    final locationIsFresh = _currentLocation.isFresh(threshold, now);
    if (locationIsFresh && vibrationIsValid(now) && speedIsValid(now)) {
      return true;
    }

    final String msg;
    if (_currentLocation.value == null) {
      msg = '[INVALID SENSOR VALUES] Location = null';
    } else if (!locationIsFresh) {
      msg = '[INVALID SENSOR VALUES] Location is stale';
    } else if (!speedIsValid(now)) {
      msg =
          '[INVALID SENSOR VALUES] Speed = ${_speed.value}, isFresh: ${_speed.isFresh(threshold, now)}';
    } else {
      msg =
          '[INVALID SENSOR VALUES] Vibration = ${_vibration.value}, isFresh: ${_vibration.isFresh(threshold, now)}';
    }
    _logger.logEvent(msg);
    _log.debug('Skipped point because a sensor reading is missing or stale.');
    return false;
  }

  bool vibrationIsValid(DateTime now) {
    final threshold = _measurementMaxAge;
    return _vibration.value != null && _vibration.isFresh(threshold, now);
  }

  bool speedIsValid(DateTime now) {
    final threshold = _measurementMaxAge;
    return _speed.value != null && _speed.isFresh(threshold, now);
  }

  void onVibrationEvent(AccelerometerEvent event) {
    final vib = _toWorldVibration(event);

    final newMag = calcVibMagnitude(vib);
    final now = DateTime.now();
    final threshold = _measurementMaxAge;

    if (_vibrationMagPeak.value == null ||
        !_vibrationMagPeak.isFresh(threshold, now) ||
        newMag > _vibrationMagPeak.value!) {
      _vibrationMagPeak = _vibrationMagPeak.update(newMag);
      _vibration = _vibration.update(vib);
      _checkReadiness();
    }
  }

  /// Converts the acceleration sample using the current rotation matrix.
  DimensionalSpec _toWorldVibration(AccelerometerEvent event) {
    final rawAccel = vm.Vector3(event.x, event.y, event.z);
    final worldAccel = _rotationMatrix.transformed(rawAccel);
    return DimensionalSpec(
      type: 'Vibration',
      xCoordinate: worldAccel.x,
      yCoordinate: worldAccel.y,
      zCoordinate: worldAccel.z,
    );
  }

  void onQuaternionEvent(List<double> event) {
    vm.Quaternion q = vm.Quaternion(event[0], event[1], event[2], event[3]);
    vm.Matrix3 rotationMatrix = q.asRotationMatrix();
    _rotationMatrix = rotationMatrix;
  }

  double calcVibMagnitude(DimensionalSpec v) {
    return sqrt(
      v.xCoordinate * v.xCoordinate +
          v.yCoordinate * v.yCoordinate +
          v.zCoordinate * v.zCoordinate,
    );
  }

  void clearSensorSnapshots() {
    _vibration = _vibration.clear();
    _vibrationMagPeak = _vibrationMagPeak.clear();
    _speed = _speed.clear();
  }

  Future<void> startRun(
    String vehicleType,
    TrackingHistoryProvider runHistoryProvider,
  ) async {
    await Future.microtask(() async {
      _history = runHistoryProvider;
      activeRun = Run.createTracking(DateTime.now(), vehicleType);
      await _logger.startRunLog(activeRun!.id);
      runIsActive.value = true;
      activeRunId.value = activeRun?.id;
      addNewPointThrottled();
      unawaited(_history.saveRecordingSnapshot(activeRun!));
      _saveTimer = Timer.periodic(Duration(seconds: 13), (_) {
        if (activeRun != null && runIsActive.value) {
          const msg = 'Updating active run on disk.';
          _log.debug(msg);
          _logger.logEvent(msg);
          activeRun?.setEndTime();
          unawaited(_history.saveRecordingSnapshot(activeRun!));
        }
      });
    });
  }

  Future<Run?> endRun() async {
    final completed = activeRun;
    if (completed == null) return null;
    completed.setEndTime();
    runIsActive.value = false;
    activeRunId.value = null;
    lastPoint.value = null;
    _saveTimer?.cancel();
    _saveTimer = null;
    clearSensorSnapshots();

    // Queue the final write even if a checkpoint is pending or the page closes.
    try {
      await _history.updateRun(completed);
    } catch (error) {
      _logger.logWarning(
        'Could not save the final run (${error.runtimeType}).',
      );
    }
    await _logger.checkPointDensity(completed);
    await _logger.endRun();
    return completed;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _saveTimer?.cancel();
    if (!_firstMeasurements.isCompleted) _firstMeasurements.complete();
    _locationSubscription?.cancel();
    _accelerometerSubscription?.cancel();
    _rotationSub?.cancel();
    _logger.dispose();
  }
}
