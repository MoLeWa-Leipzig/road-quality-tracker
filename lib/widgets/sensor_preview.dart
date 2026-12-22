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

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';
import 'package:road_quality_tracker/models/location_spec.dart';

Widget _sensorSection(String title, Widget reading) {
  return Column(
    children: [
      Text(title, style: const TextStyle(fontSize: 22)),
      const SizedBox(height: 10),
      reading,
      const SizedBox(height: 20),
    ],
  );
}

Text _measurementText(
  BuildContext context,
  String? reading, {
  required String placeholder,
}) {
  final theme = Theme.of(context).textTheme;
  if (reading == null) {
    return Text(
      placeholder,
      style: theme.labelMedium?.copyWith(
        color: Colors.grey,
        fontStyle: FontStyle.italic,
      ),
    );
  }
  return Text(
    reading,
    style: theme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
    textAlign: TextAlign.center,
  );
}

class PlainCoordinateOutput extends StatelessWidget {
  final LocationSpec? location;
  const PlainCoordinateOutput({super.key, this.location});
  @override
  Widget build(BuildContext context) {
    return _sensorSection(
      'Current location',
      _measurementText(
        context,
        location == null
            ? null
            : 'Lat: ${location!.latitude.toStringAsFixed(6)}\n'
                'Lon: ${location!.longitude.toStringAsFixed(6)}',
        placeholder: 'No location yet',
      ),
    );
  }
}

class PlainValueOutput extends StatelessWidget {
  final String identifier;
  final double? value;
  final String unit;
  const PlainValueOutput({
    super.key,
    required this.identifier,
    required this.unit,
    this.value,
  });
  @override
  Widget build(BuildContext context) {
    return _sensorSection(
      'Current $identifier',
      _measurementText(
        context,
        value == null ? null : '${value!.toStringAsFixed(2)} $unit',
        placeholder: 'No ${identifier.toLowerCase()} yet',
      ),
    );
  }
}

class PlainSensorOutput extends StatelessWidget {
  final String type;
  final List valueList;
  const PlainSensorOutput({
    super.key,
    required this.type,
    required this.valueList,
  });
  @override
  Widget build(BuildContext context) {
    return _sensorSection(
      type,
      valueList.isNotEmpty
          ? Text(
            'X: ${valueList[0].x.toStringAsFixed(2)}, '
            'Y: ${valueList[0].y.toStringAsFixed(2)}, '
            'Z: ${valueList[0].z.toStringAsFixed(2)}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
          )
          : const Text('No data available', style: TextStyle(fontSize: 16)),
    );
  }
}

class PreRunSensorCard extends StatelessWidget {
  final RunTracker? runTracker;
  final LabelingController? labelingController;
  const PreRunSensorCard({super.key, this.runTracker, this.labelingController});

  @override
  Widget build(BuildContext context) {
    assert(runTracker != null || labelingController != null);
    ValueListenable<LocationSpec?> gpsOrigin =
        runTracker != null
            ? runTracker!.currentRawLocation
            : labelingController!.currentRawLocation;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 75),
                if (labelingController != null) const SizedBox(height: 75),
                ValueListenableBuilder<LocationSpec?>(
                  valueListenable: gpsOrigin,
                  builder:
                      (context, loc, _) => PlainCoordinateOutput(location: loc),
                ),
                if (runTracker != null) ...[
                  SizedBox(height: 17),
                  ValueListenableBuilder<double?>(
                    valueListenable: runTracker!.currentRawSpeed,
                    builder:
                        (context, speed, _) => PlainValueOutput(
                          identifier: 'speed',
                          value: speed,
                          unit: 'km/h',
                        ),
                  ),
                  const SizedBox(height: 17),
                  ValueListenableBuilder<List<AccelerometerEvent>>(
                    valueListenable: runTracker!.currentRawVibration,
                    builder:
                        (context, vib, _) => PlainSensorOutput(
                          type: 'Current vibration',
                          valueList: vib,
                        ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
