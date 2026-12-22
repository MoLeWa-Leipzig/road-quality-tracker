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

import '../config/history_config.dart';
import '../models/label.dart';
import '../models/run.dart';
import '../utils/vehicle_icons.dart';

class HistoryEntryCard extends StatelessWidget {
  final HistoryMode mode;
  final Widget actionButtons;
  final Widget selectionControls;
  final bool isSelecting;
  final bool isRunning;
  final Run run;
  final bool isExpanded;
  final VoidCallback onTap;
  final Color? titleColor;
  final String? nounSingular;

  const HistoryEntryCard({
    super.key,
    required this.isSelecting,
    required this.isRunning,
    required this.actionButtons,
    required this.selectionControls,
    required this.onTap,
    required this.run,
    required this.mode,
    this.isExpanded = false,
    this.titleColor,
    this.nounSingular,
  });

  // Run generates titles using EEEE, dd.MM.yyyy HH:mm:ss.
  static final _generatedTitle = RegExp(
    r'^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), '
    r'\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}:\d{2}$',
  );

  String _historyTitle(String name) {
    if (!_generatedTitle.hasMatch(name)) return name;

    final weekdayEnd = name.indexOf(',');
    return '${name.substring(0, 3)}${name.substring(weekdayEnd)}';
  }

  int _countLabeledPoints(RoadLabel label) =>
      run.labeledPoints.where((point) => point.label == label).length;

  int _countPotholes() =>
      run.labeledPoints.where((point) => point.isPothole).length;

  @override
  Widget build(BuildContext context) {
    final Icon leadingIcon =
        (mode == HistoryMode.labeling)
            ? Icon(Icons.add_location_alt, size: 20, color: Colors.grey[600])
            : Icon(
              vehicleIconFor(run.vehicleType),
              size: 20,
              color: Colors.grey[600],
            );
    final ns = nounSingular ?? 'Run';

    Row detailRow(String label, String value) {
      return Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          Text(value),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      child: Card(
        elevation: 0.5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 1.0,
                  vertical: 3.0,
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: Text(
                    _historyTitle(run.name),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color:
                          titleColor ?? Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                  subtitle: Row(
                    children: [
                      leadingIcon,
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          "$ns on ${run.startTime.toLocal().toString().split('.').first.substring(0, 16)}",
                        ),
                      ),
                    ],
                  ),
                  trailing:
                      isSelecting
                          ? selectionControls
                          : isRunning
                          ? Padding(
                            padding: const EdgeInsets.only(right: 12.0),
                            child: Text(
                              "Currently Running ..",
                              style: TextStyle(
                                fontStyle: FontStyle.italic,
                                color: Colors.green[600],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                          : actionButtons,
                ),
              ),
              if (isExpanded)
                Padding(
                  padding: EdgeInsets.fromLTRB(26, 0, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(),
                      const SizedBox(height: 6),
                      if (mode == HistoryMode.tracking) ...[
                        detailRow("Vehicle type: ", run.vehicleType ?? '-'),
                        const SizedBox(height: 4),
                        detailRow("Duration: ", run.getFormattedDuration()),
                        const SizedBox(height: 4),
                        detailRow("Points: ", "${run.runPoints.length}"),
                      ] else ...[
                        // Labeling session details
                        // Top: Duration & Total Points
                        detailRow("Duration: ", run.getFormattedDuration()),
                        const SizedBox(height: 4),
                        detailRow("Points: ", "${run.labeledPoints.length}"),
                        const SizedBox(height: 6),

                        // One line: Good, Medium, Bad, Potholes
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            detailRow(
                              "Good: ",
                              "${_countLabeledPoints(RoadLabel.good)}",
                            ),
                            const SizedBox(width: 3),
                            detailRow(
                              "Medium: ",
                              "${_countLabeledPoints(RoadLabel.medium)}",
                            ),
                            const SizedBox(width: 3),
                            detailRow(
                              "Bad: ",
                              "${_countLabeledPoints(RoadLabel.bad)}",
                            ),
                            const SizedBox(width: 3),
                            detailRow("Potholes: ", "${_countPotholes()}"),
                          ],
                        ),
                      ],
                      // Tags section
                      const SizedBox(height: 6),
                      const Divider(),
                      if (run.tags.isNotEmpty) ...[
                        Text(
                          "Tags:",
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final t in run.tags)
                                Chip(
                                  label: Text(
                                    t,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  backgroundColor:
                                      Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerHighest,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: -2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide.none,
                                  ),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                            ],
                          ),
                        ),
                      ] else
                        Row(
                          children: [
                            Text(
                              "Tags:",
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const Text(" No tags"),
                          ],
                        ),
                      const SizedBox(height: 7),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
