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

import '../widgets/history_selection_bar.dart';
import '../widgets/history_entry_card.dart';
import '../utils/text_utils.dart';
import '../widgets/history_edit_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/pages/log_page.dart';
import 'package:road_quality_tracker/config/history_config.dart';
import 'package:road_quality_tracker/services/label_controller.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/run_tracker.dart';
import '../services/run_history_provider.dart';
import '../models/run.dart';

enum SelectionType { none, upload, download }

class HistoryPage extends StatefulWidget {
  final RunLogger logger;
  const HistoryPage({super.key, required this.logger});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late RunLogger logger;
  late TrackingHistoryProvider _trackingHistory;
  late LabelingHistoryProvider _labelingHistory;
  HistoryMode _currentHistoryMode = HistoryMode.tracking;

  // Dynamic mode run type getters
  String get runTypeSingular =>
      _currentHistoryMode == HistoryMode.tracking ? 'Run' : 'Session';
  String get runTypePlural =>
      _currentHistoryMode == HistoryMode.tracking ? 'runs' : 'sessions';

  Color? _currentColor;
  Color get currentColor =>
      _currentColor ?? Theme.of(context).colorScheme.primary;

  // tab specific attributes
  int? _expandedIndex;
  SelectionType _selectionType = SelectionType.none;
  Set<String> _selectedRunIds = {};

  HistoryProvider get activeHistoryProvider =>
      _currentHistoryMode == HistoryMode.tracking
          ? _trackingHistory
          : _labelingHistory;

  ValueListenable<String?> get activeRunIdListenable =>
      _currentHistoryMode == HistoryMode.tracking
          ? RunTracker.activeRunId
          : LabelingController.activeRunId;

  List<Run> get completedRuns =>
      activeHistoryProvider.completedRuns.reversed.toList();

  int get _currentTabIndex =>
      _currentHistoryMode == HistoryMode.tracking ? 0 : 1;

  @override
  void initState() {
    super.initState();
    logger = widget.logger;
    _trackingHistory = context.read<TrackingHistoryProvider>();
    _labelingHistory = context.read<LabelingHistoryProvider>();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cs = Theme.of(context).colorScheme;
    _currentColor ??=
        _currentHistoryMode == HistoryMode.tracking ? cs.primary : cs.tertiary;
  }

  /// Resets selection inside the caller's existing setState callback.
  void _resetSelection() {
    _selectionType = SelectionType.none;
    _selectedRunIds.clear();
  }

  void _onHistoryTabTapped(int index) {
    setState(() {
      _currentHistoryMode =
          index == 0 ? HistoryMode.tracking : HistoryMode.labeling;
      // reset tab
      _expandedIndex = null;
      _resetSelection();
      final cs = Theme.of(context).colorScheme;
      _currentColor =
          _currentHistoryMode == HistoryMode.tracking
              ? cs.primary
              : cs.tertiary;
    });
  }

  void _uploadRuns() {
    logger.logEvent('[HISTORY PAGE] Uploading Runs.');
    setState(() {
      if (_selectionType != SelectionType.upload) {
        _selectionType = SelectionType.upload;
        _selectedRunIds = _selectableRunIds(unsyncedOnly: true);
      } else {
        _resetSelection();
      }
    });
  }

  void _downloadRuns() {
    logger.logEvent('[HISTORY PAGE] Downloading Runs.');
    setState(() {
      if (_selectionType != SelectionType.download) {
        _selectionType = SelectionType.download;
        _selectedRunIds = _selectableRunIds(); // select all by default
      } else {
        _resetSelection();
      }
    });
  }

  bool _canUpload(Run run) => run.id != activeRunIdListenable.value;

  Set<String> _selectableRunIds({bool unsyncedOnly = false}) {
    return {
      for (final run in completedRuns)
        if ((_selectionType != SelectionType.upload || _canUpload(run)) &&
            (!unsyncedOnly || !run.isSynced))
          run.id,
    };
  }

  bool _areAllSelected() {
    final allIds = _selectableRunIds();
    return _selectedRunIds.containsAll(allIds) && allIds.isNotEmpty;
  }

  Widget header(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 17),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                _selectionType == SelectionType.none
                    ? "$runTypeSingular history"
                    : _selectionType == SelectionType.upload
                    ? "Upload $runTypePlural"
                    : "Download $runTypePlural",
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: Colors.black),
              ),
            ),
            const SizedBox(width: 8),
            Stack(
              alignment: Alignment.topRight,
              children: [
                SizedBox(
                  height: 48,
                  width: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LogPage()),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(
                        0,
                      ), // icon is already centered
                      elevation: 1,
                    ),
                    child: Icon(
                      Icons.bug_report,
                      color: currentColor,
                      size: 22,
                      semanticLabel: 'View logs',
                    ),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: hasUnreviewedLogsNotifier,
                  builder: (context, hasUnreviewed, _) {
                    if (!hasUnreviewed) {
                      return const SizedBox.shrink();
                    }
                    return Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.red, width: 1),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Divider(
          thickness: 1.3,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          height: 1,
        ),
      ],
    );
  }

  Widget runListView(BuildContext context) {
    final visibleRuns = completedRuns;
    final activeRunId = activeRunIdListenable.value;
    return Expanded(
      child: ListView.builder(
        itemCount: visibleRuns.length,
        itemBuilder: (context, index) {
          final run = visibleRuns[index];
          final isExpanded = _expandedIndex == index;
          final isRunning = run.id == activeRunId;

          return HistoryEntryCard(
            onTap: () {
              logger.logEvent('[HISTORY PAGE] Tapped run to see more details.');
              setState(() {
                _expandedIndex = isExpanded ? null : index;
              });
            },
            isSelecting:
                _selectionType == SelectionType.download ||
                (_selectionType == SelectionType.upload && !isRunning),
            isExpanded: isExpanded,
            isRunning: isRunning,
            run: run,
            actionButtons: _buildActionButtons(run),
            selectionControls: _buildSelectionControls(run),
            mode: _currentHistoryMode,
            titleColor: currentColor,
            nounSingular: runTypeSingular,
          );
        },
      ),
    );
  }

  ButtonStyle _historyActionButtonStyle() {
    return ElevatedButton.styleFrom(
      foregroundColor: currentColor,
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      elevation: 3,
    );
  }

  Future<void> _submitSelection(BuildContext context) async {
    if (_selectionType == SelectionType.upload) {
      logger.logEvent('[HISTORY PAGE] Uploading runs.');
      await activeHistoryProvider.uploadSelectedRuns(
        context,
        _selectedRunIds,
        activeRunId: activeRunIdListenable.value,
      );
    } else if (_selectionType == SelectionType.download) {
      logger.logEvent('[HISTORY PAGE] Downloading runs.');
      activeHistoryProvider.downloadSelectedRuns(context, _selectedRunIds);
    }
    if (!mounted) return;
    setState(() {
      _resetSelection();
    });
  }

  Widget lowerButtons(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLabeling = _currentHistoryMode == HistoryMode.labeling;
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      child:
          _selectionType == SelectionType.none
              ? OverflowBar(
                alignment: MainAxisAlignment.spaceEvenly,
                overflowAlignment: OverflowBarAlignment.center,
                overflowSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: completedRuns.isNotEmpty ? _downloadRuns : null,
                    icon: Icon(Icons.download),
                    label: Text("Download $runTypePlural"),
                    style: _historyActionButtonStyle(),
                  ),
                  ElevatedButton.icon(
                    onPressed:
                        completedRuns.any(_canUpload) ? _uploadRuns : null,
                    icon: Icon(Icons.upload),
                    label: Text("Upload unsynced"),
                    style: _historyActionButtonStyle(),
                  ),
                ],
              )
              : Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _resetSelection();
                      });
                    },
                    icon: Icon(Icons.close),
                    label: Text("Cancel"),
                    style:
                        isLabeling
                            ? OutlinedButton.styleFrom(
                              foregroundColor: colors.tertiary,
                              side: BorderSide(color: colors.tertiary),
                            )
                            : null,
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _submitSelection(context),
                    icon: Icon(
                      _selectionType == SelectionType.upload
                          ? Icons.upload
                          : Icons.download,
                    ),
                    label: Text(
                      _selectionType == SelectionType.upload
                          ? "Submit upload"
                          : "Download $runTypePlural",
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          isLabeling ? colors.tertiary : colors.secondary,
                      foregroundColor:
                          isLabeling ? colors.onTertiary : colors.onSecondary,
                    ),
                  ),
                ],
              ),
    );
  }

  Widget actionHeaderMode(BuildContext context) {
    final isLabeling = _currentHistoryMode == HistoryMode.labeling;
    final content = Column(
      children: [
        const SizedBox(height: 15),
        if (_selectionType != SelectionType.none)
          HistorySelectionBar(
            isUpload: _selectionType == SelectionType.upload,
            isLabeling: isLabeling,
            recordTypePlural: runTypePlural,
            allSelected: _areAllSelected(),
            onSelectAllChanged: (checked) {
              logger.logEvent(
                '[HISTORY PAGE] Tapped select-all checkbox, with checked=$checked.',
              );
              setState(() {
                if (checked == true) {
                  _selectedRunIds = _selectableRunIds();
                } else {
                  _selectedRunIds.clear();
                }
              });
            },
          ),
        runListView(context),
        SizedBox(height: 15),
        lowerButtons(context),
        SizedBox(height: 20),
      ],
    );
    if (!isLabeling) return content;

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return CheckboxTheme(
      data: theme.checkboxTheme.copyWith(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected) &&
              !states.contains(WidgetState.disabled)) {
            return colors.tertiary;
          }
          return theme.checkboxTheme.fillColor?.resolve(states);
        }),
        checkColor: WidgetStatePropertyAll(colors.onTertiary),
      ),
      child: content,
    );
  }

  Widget overviewMode(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: _currentTabIndex,
      child: Column(
        children: [
          TabBar(
            onTap: _onHistoryTabTapped,
            labelColor: currentColor,
            unselectedLabelColor:
                Theme.of(context).colorScheme.onSurfaceVariant,
            indicatorColor: currentColor,
            tabs: [
              Tab(text: 'Tracking runs', icon: Icon(Icons.sensors)),
              Tab(
                text: 'Labeling sessions',
                icon: Icon(Icons.add_location_alt),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [_tabPane(context), _tabPane(context)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabPane(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 15),
        runListView(context),
        const SizedBox(height: 15),
        lowerButtons(context),
        const SizedBox(height: 20),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surfaceBright,
        appBar: AppBar(title: header(context), toolbarHeight: 70),
        body: ListenableBuilder(
          listenable: activeRunIdListenable,
          builder: (context, _) {
            final isUploading =
                _currentHistoryMode == HistoryMode.tracking
                    ? context.watch<TrackingHistoryProvider>().isUploading
                    : context.watch<LabelingHistoryProvider>().isUploading;

            return Stack(
              children: [
                (_selectionType != SelectionType.none)
                    ? actionHeaderMode(context)
                    : overviewMode(context),
                if (isUploading)
                  Positioned.fill(
                    child: AbsorbPointer(
                      absorbing: true,
                      child: Container(
                        color: Colors.black.withAlpha(100),
                        child: const Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  IconButton _buildSyncStatus(Run run) {
    return IconButton(
      icon: Icon(
        run.isSynced ? Icons.cloud_done : Icons.cloud_upload,
        color: run.isSynced ? Colors.green[800] : Colors.grey,
        size: 20,
      ),
      tooltip: "Sync status",
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: 32, height: 32),
      onPressed: null,
    );
  }

  Widget _buildSelectionControls(Run run) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSyncStatus(run),
        Checkbox(
          value: _selectedRunIds.contains(run.id),
          onChanged: (checked) {
            setState(() {
              if (checked == true) {
                _selectedRunIds.add(run.id);
              } else {
                _selectedRunIds.remove(run.id);
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildActionButtons(Run run) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSyncStatus(run),
        IconButton(
          icon: Icon(Icons.delete, size: 20),
          tooltip: "Delete ${runTypeSingular.toLowerCase()}",
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: 32, height: 32),
          onPressed: () => _deleteRun(context, run),
        ),
        IconButton(
          icon: Icon(Icons.edit, size: 20),
          tooltip: "Edit ${runTypeSingular.toLowerCase()}",
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: 32, height: 32),
          onPressed: () => _editRun(context, run),
        ),
      ],
    );
  }

  void _editRun(BuildContext context, Run run) {
    logger.logEvent('[HISTORY PAGE] Opening Edit Run Dialog.');
    final history = activeHistoryProvider;
    final recordType = runTypeSingular;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (dialogContext) => HistoryEditDialog(
            runTypeSingular: recordType,
            isTracking: run.isTracking,
            initialName: run.name,
            initialVehicle: run.vehicleType,
            initialTags: run.tags,
            onCancel: () {
              logger.logEvent('[HISTORY PAGE] Canceled Edit Run Dialog.');
              Navigator.pop(dialogContext);
            },
            onSave: (edit) async {
              if (!mounted) return;
              await _saveRunEdits(history, run, edit);
            },
          ),
    );
  }

  Future<void> _saveRunEdits(
    HistoryProvider history,
    Run run,
    HistoryEditResult edit,
  ) async {
    logger.logEvent('[HISTORY PAGE] Saving edits for run ${run.id}.');
    final name = edit.name.trim();
    String? vehicleType;
    if (run.isTracking) {
      final customVehicle = edit.customVehicle.trim();
      if (edit.selectedVehicle == 'Custom') {
        vehicleType =
            customVehicle.isEmpty ? null : capitaliseWords(customVehicle);
      } else {
        vehicleType = edit.selectedVehicle;
      }
    }

    await history.updateRun(
      run,
      name: name.isEmpty ? null : name,
      vehicleType: vehicleType,
      tags: edit.tags,
    );
  }

  void _deleteRun(BuildContext context, Run run) {
    logger.logEvent('[HISTORY PAGE] Opening Delete Run Dialog.');
    ColorScheme appColorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text("Delete ${runTypeSingular.toLowerCase()}"),
            content: Text(
              "Are you sure you want to delete this ${runTypeSingular.toLowerCase()}:\n\n > ${run.name} ? \n\nThis cannot be undone!",
            ),
            actions: [
              TextButton(
                child: Text("Cancel"),
                onPressed: () {
                  logger.logEvent('[HISTORY PAGE] Canceled Delete Run Dialog.');
                  Navigator.pop(context);
                },
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: appColorScheme.secondary,
                  foregroundColor: appColorScheme.onSecondary,
                ),
                child: Text("Delete"),
                onPressed: () async {
                  logger.logEvent(
                    '[HISTORY PAGE] Deleting run with id ${run.id}.',
                  );
                  await run.delete();
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  setState(() {});
                },
              ),
            ],
          ),
    );
  }
}
