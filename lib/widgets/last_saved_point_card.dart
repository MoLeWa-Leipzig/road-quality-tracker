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
import 'package:road_quality_tracker/models/label.dart';

class LastSavedPointCard extends StatelessWidget {
  final LabeledPoint? lastPoint;
  final int? lastPointNr;

  const LastSavedPointCard({
    super.key,
    required this.lastPoint,
    required this.lastPointNr,
  });

  String _t2(int x) => x.toString().padLeft(2, '0');
  String _fmtTime(DateTime? t) =>
      (t == null) ? '—' : '${_t2(t.hour)}:${_t2(t.minute)}:${_t2(t.second)}';
  String _fmt(double v) => v.toStringAsFixed(5);

  (String, Color) _meta(RoadLabel? r) {
    switch (r) {
      case RoadLabel.bad:
        return ('BAD', Colors.red.shade700);
      case RoadLabel.medium:
        return ('MEDIUM', Colors.amber.shade700);
      case RoadLabel.good:
        return ('GOOD', Colors.green.shade700);
      default:
        return ('—', Colors.grey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final labelStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    final valueStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w500,
    );

    final (labelText, labelColor) = _meta(lastPoint?.label);
    final lat = lastPoint?.location.latitude;
    final lon = lastPoint?.location.longitude;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      elevation: 2,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Last saved point',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.tertiary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
                Expanded(
                  child: Text(
                    (lastPointNr == null) ? 'Nr: —' : 'Nr: $lastPointNr',
                    style: valueStyle,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Label', style: labelStyle),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: labelColor.withAlpha(112),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: labelColor.withAlpha(300)),
                      ),
                      child: Text(
                        labelText,
                        style: Theme.of(
                          context,
                        ).textTheme.labelMedium?.copyWith(
                          color: labelColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(_fmtTime(lastPoint?.timestamp), style: valueStyle),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 4),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Location', style: labelStyle),
                Expanded(
                  child: Text(
                    (lat == null || lon == null)
                        ? '—'
                        : 'Lat ${_fmt(lat)} • Lon ${_fmt(lon)}',
                    style: valueStyle,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
