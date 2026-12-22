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

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:road_quality_tracker/config/log_storage_keys.dart';
import 'package:road_quality_tracker/models/run.dart';
import 'package:road_quality_tracker/models/run_log.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';
import 'package:share_plus/share_plus.dart';

final ValueNotifier<bool> hasUnreviewedLogsNotifier = ValueNotifier(false);

Future<void> updateUnreviewedLogState() async {
  final bugBox =
      Hive.isBoxOpen(LogStorageKeys.bugReportsBox)
          ? Hive.box(LogStorageKeys.bugReportsBox)
          : await Hive.openBox(LogStorageKeys.bugReportsBox);

  final hasUnreviewed = bugBox.values.cast<RunLog>().any(
    (log) => !log.reviewed,
  );
  hasUnreviewedLogsNotifier.value = hasUnreviewed;
}

class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  late List<RunLog> logs = [];
  late List<Run?> runs = [];

  RunLog? lastNormalLog;
  Run? lastNormalRun;

  @override
  void initState() {
    super.initState();
    setupLogs();
  }

  Future<void> setupLogs() async {
    final trackingHistory = Provider.of<TrackingHistoryProvider>(
      context,
      listen: false,
    );
    final bugBox =
        Hive.isBoxOpen(LogStorageKeys.bugReportsBox)
            ? Hive.box(LogStorageKeys.bugReportsBox)
            : await Hive.openBox(LogStorageKeys.bugReportsBox);
    logs = bugBox.values.cast<RunLog>().toList().reversed.toList();

    runs = logs.map((log) => trackingHistory.getRunById(log.runId)).toList();

    final liveBox =
        Hive.isBoxOpen(LogStorageKeys.currentBox)
            ? Hive.box(LogStorageKeys.currentBox)
            : await Hive.openBox(LogStorageKeys.currentBox);

    lastNormalLog = liveBox.get(LogStorageKeys.lastNormalRun);
    if (lastNormalLog != null) {
      lastNormalRun = trackingHistory.getRunById(lastNormalLog!.runId);
    }

    if (mounted) setState(() {});
  }

  String _formatLogTime(DateTime timestamp) {
    return DateFormat('yyyy-MM-dd – kk:mm').format(timestamp);
  }

  void _confirmDeleteLog(BuildContext context, RunLog log, Run? run) {
    String title = run != null ? run.name : '';
    if (run == null) {
      final shortId = log.runId.substring(0, 5);
      final dateStr = _formatLogTime(log.startTime);
      title = "Log $shortId – $dateStr";
    }

    _showDeleteConfirmation(
      context,
      title: "Delete log",
      message:
          "Are you sure you want to delete the log:\n\n\t\t $title ?\n\nThis cannot be undone!",
      onDelete: () => _deleteLog(log),
    );
  }

  void _showDeleteConfirmation(
    BuildContext context, {
    required String title,
    required String message,
    required Future<void> Function() onDelete,
  }) {
    final scheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.secondary,
                  foregroundColor: scheme.onSecondary,
                ),
                onPressed: () async {
                  Navigator.pop(dialogContext); // close confirmation dialog
                  await onDelete();
                },
                child: const Text("Delete"),
              ),
            ],
          ),
    );
  }

  Future<void> _confirmClearLogs(BuildContext context) async {
    _showDeleteConfirmation(
      context,
      title: "Clear all logs",
      message:
          "\nAre you sure you want to delete ALL logs?\n\nThis cannot be undone!",
      onDelete: clearAllLogs,
    );
  }

  Future<void> _deleteLog(RunLog log) async {
    if (!log.isInBox) return;
    final bugBox = Hive.box(LogStorageKeys.bugReportsBox);
    await bugBox.delete(log.key);
    await updateUnreviewedLogState();
    if (!mounted) return;

    final index = logs.indexOf(log);
    if (index < 0) return;
    setState(() {
      logs.removeAt(index);
      runs.removeAt(index);
    });
  }

  Future<void> clearAllLogs() async {
    final bugBox = Hive.box(LogStorageKeys.bugReportsBox);
    await bugBox.clear();
    await updateUnreviewedLogState();
    if (!mounted) return;
    setState(() {
      logs.clear();
      runs.clear();
    });
  }

  String _formatRunJson(Run run) {
    return const JsonEncoder.withIndent('  ').convert(run.toJson());
  }

  String _buildCombinedExport(RunLog log, Run? run) {
    final logText = log.toFormattedString();
    final runJson =
        run != null ? _formatRunJson(run) : '⚠️ Matching run not found.\n';

    return '''
----------- LOG -----------

$logText

----- RUN DATA (JSON) -----

$runJson
''';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 15),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Run logs', style: Theme.of(context).textTheme.titleLarge),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(
              thickness: 1.3,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1,
            ),
            const SizedBox(height: 16),
          ],
        ),
        toolbarHeight: 100,
      ),
      body:
          logs.isEmpty && lastNormalLog == null
              ? const Center(child: Text("No logs found."))
              : ListView(
                children: [
                  if (lastNormalLog != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text(
                        "Last normal run",
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    buildLastNormalRunCard(),
                    SizedBox(height: 5),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Divider(
                        thickness: 1.2,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurfaceVariant.withAlpha(85),
                      ),
                    ),
                    SizedBox(height: 5),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      "Bug reports",
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.secondary,
                      ),
                    ),
                  ),
                  if (logs.isEmpty)
                    Center(
                      child: Column(
                        children: [
                          SizedBox(height: 40),
                          Text(
                            "No bug reports saved at the moment.",
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.secondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...List.generate(
                      logs.length,
                      (index) => buildBugLogTile(index),
                    ),
                ],
              ),
      bottomNavigationBar:
          logs.isEmpty
              ? null
              : Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 50),
                child: ElevatedButton.icon(
                  onPressed: () => _confirmClearLogs(context),
                  icon: const Icon(Icons.delete_forever),
                  label: const Text('Clear all logs'),
                ),
              ),
    );
  }

  AlertDialog _buildLogDetailsDialog(
    BuildContext dialogContext,
    RunLog log,
    Run? run, {
    required String title,
    required VoidCallback onShare,
    VoidCallback? onDelete,
  }) {
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Text(
            '${log.toFormattedString()}\n\n'
            '–––––––––––––––––––––––––––––––\n\n'
            'Run data\n\n'
            '${run != null ? _formatRunJson(run) : "Run not found."}',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text("Close"),
        ),
        if (onDelete != null)
          ElevatedButton.icon(
            icon: const Icon(Icons.delete),
            label: const Text("Delete"),
            onPressed: onDelete,
          ),
        ElevatedButton.icon(
          icon: const Icon(Icons.share),
          label: const Text("Share"),
          onPressed: onShare,
        ),
      ],
    );
  }

  Widget buildBugLogTile(int index) {
    final log = logs[index];
    final run = runs[index];
    final title = (run?.name.isNotEmpty ?? false) ? run!.name : log.runId;

    void shareLog() {
      final exportText = _buildCombinedExport(log, run);
      SharePlus.instance.share(
        ShareParams(text: exportText, subject: 'Run log for: $title'),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6),
      child: Card(
        elevation: 1.5,
        child: ListTile(
          title: Row(
            children: [
              if (!log.reviewed)
                const Padding(
                  padding: EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 20.0),
                  child: Icon(Icons.circle, size: 6, color: Colors.red),
                ),
              Expanded(child: Text(title)),
            ],
          ),
          subtitle: Text('${log.warnings.length} warning(s)'),
          trailing: IconButton(
            icon: const Icon(Icons.share),
            onPressed: shareLog,
          ),
          onTap: () async {
            await showDialog(
              context: context,
              builder:
                  (dialogContext) => _buildLogDetailsDialog(
                    dialogContext,
                    log,
                    run,
                    title: "Run log for: \n$title",
                    onDelete: () {
                      Navigator.pop(dialogContext);
                      if (mounted) _confirmDeleteLog(context, log, run);
                    },
                    onShare: shareLog,
                  ),
            );

            await _markLogReviewed(log);
          },
        ),
      ),
    );
  }

  Future<void> _markLogReviewed(RunLog log) async {
    if (log.reviewed || !log.isInBox) return;
    log.reviewed = true;
    await log.save();
    await updateUnreviewedLogState();
    if (mounted) setState(() {});
  }

  Widget buildLastNormalRunCard() {
    if (lastNormalLog == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final exportText = _buildCombinedExport(lastNormalLog!, lastNormalRun);

    void shareLog() {
      SharePlus.instance.share(
        ShareParams(text: exportText, subject: 'Last normal run log'),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
      child: Card(
        elevation: 1.5,
        color: theme.colorScheme.surfaceBright,
        child: ListTile(
          title: Text(
            lastNormalRun != null
                ? lastNormalRun!.name
                : _formatLogTime(lastNormalLog!.startTime),
          ),
          subtitle: Text('No warning(s)'),
          trailing: IconButton(
            icon: const Icon(Icons.share),
            onPressed: shareLog,
          ),
          onTap: () {
            showDialog(
              context: context,
              builder:
                  (dialogContext) => _buildLogDetailsDialog(
                    dialogContext,
                    lastNormalLog!,
                    lastNormalRun,
                    title: "Last normal run log",
                    onShare: shareLog,
                  ),
            );
          },
        ),
      ),
    );
  }
}
