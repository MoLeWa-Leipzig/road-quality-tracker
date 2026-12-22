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

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import '../models/run.dart';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:road_quality_tracker/services/device_meta_service.dart';
import '../config/history_config.dart';
import '../config/settings_keys.dart';
import '../utils/basic_auth.dart';
import '../utils/app_log.dart';
import 'url_routes.dart';

class UploadResult {
  static const invalidEndpoint = -2;

  final bool success;
  final int statusCode;
  UploadResult(this.success, this.statusCode);
}

class HistoryProvider with ChangeNotifier {
  late final _log = AppLog('History:${config.mode.name}');

  static const _uploadTimeout = Duration(seconds: 30);

  late final Box<Run> _box;
  final FlutterSecureStorage storage;

  HistoryProvider({required this.config, FlutterSecureStorage? storageOverride})
    : storage = storageOverride ?? const FlutterSecureStorage() {
    _box = Hive.box<Run>(config.boxName);
  }

  final HistoryConfig config;

  List<Run> get completedRuns => _box.values.toList();

  /// Selects a snapshot in stored order for upload or download.
  List<Run> _runsForIds(Set<String> selectedRunIds) {
    return completedRuns.where((r) => selectedRunIds.contains(r.id)).toList();
  }

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  void _setUploading(bool v) {
    _isUploading = v;
    notifyListeners();
  }

  Run? getRunById(String runId) {
    try {
      return _box.values.where((run) => run.id == runId).firstOrNull;
    } catch (e) {
      _log.error('Could not retrieve run (${e.runtimeType}).');
      return null;
    }
  }

  Run? getMostRecentRun() {
    if (_box.isEmpty) return null;
    // Keep the later stored run when start times tie.
    return _box.values.reduce(
      (latest, run) => latest.startTime.isAfter(run.startTime) ? latest : run,
    );
  }

  Future<void> addRun(Run run) async {
    assert(config.belongs(run), 'Wrong runType for ${config.mode}');
    await _box.add(run);
    _log.debug('Stored records: ${_box.length}.');
    notifyListeners();
  }

  // Hive queues disk writes in order; do not discard newer edits while busy.
  Future<void> _saveRun(int index, Run updatedRun) async {
    assert(config.belongs(updatedRun), 'Wrong runType for ${config.mode}');
    if (index >= 0 && index < _box.length) {
      await _box.putAt(index, updatedRun);
      notifyListeners();
    } else {
      await _box.add(updatedRun);
      notifyListeners();
      _log.warning('Save index was out of bounds. Added a new record.');
    }
  }

  bool _savingRecordingSnapshot = false;

  /// A later checkpoint retries failed writes using the recorder's full state.
  Future<void> saveRecordingSnapshot(Run run) async {
    if (_savingRecordingSnapshot) return;
    _savingRecordingSnapshot = true;
    try {
      await updateRun(run);
    } catch (error) {
      _log.warning('Could not save recording snapshot (${error.runtimeType}).');
    } finally {
      _savingRecordingSnapshot = false;
    }
  }

  Future<void> updateRun(
    Run run, {
    String? name,
    String? vehicleType,
    List<String>? tags,
  }) async {
    assert(config.belongs(run), 'Wrong runType for ${config.mode}');
    final snapshot = run.copy();
    if (name != null) snapshot.name = name;
    if (vehicleType != null) snapshot.vehicleType = vehicleType;
    if (tags != null) snapshot.tags = List.of(tags);
    for (final (index, storedRun) in _box.values.indexed) {
      if (storedRun.id == run.id) {
        if (snapshot.name != storedRun.name ||
            snapshot.vehicleType != storedRun.vehicleType ||
            !listEquals(snapshot.tags, storedRun.tags)) {
          snapshot.isSynced = false;
        }
        await _saveRun(index, snapshot);
        return;
      }
    }

    _log.debug('Record not found. Saving a new one.');
    await addRun(snapshot);
  }

  void deleteRun(int index) {
    _box.deleteAt(index);
    notifyListeners();
  }

  void clearAllRuns() {
    _box.clear();
    notifyListeners();
  }

  Future<void> uploadSelectedRuns(
    BuildContext context,
    Set<String> selectedRunIds, {
    required String? activeRunId,
  }) async {
    final runsToUpload = _runsForIds(selectedRunIds)
      ..removeWhere((run) => run.id == activeRunId);
    if (runsToUpload.isEmpty) return;

    _setUploading(true);

    try {
      final meta = await DeviceMetaService.getMetaData();
      final jsonString = _buildJsonWithMetadata(runsToUpload, meta);

      final uploadResult = await makeUploadApiCall(jsonString, config.urlKey);

      if (uploadResult.success) {
        _log.info('Uploaded ${runsToUpload.length} records.');
        final statusSaved = await _saveUploadedStatus(runsToUpload);
        if (context.mounted) {
          if (statusSaved) {
            _showUploadSuccess(context, 'Upload successful!');
          } else {
            _showUploadError(
              context,
              'Upload accepted, but sync status could not be saved.',
              duration: const Duration(seconds: 3),
            );
          }
        }
      } else if (uploadResult.statusCode == 413) {
        // fallback if 413 (payload too large)
        if (context.mounted) {
          await uploadSingles(
            context,
            runsToUpload,
            meta,
            urlKey: config.urlKey,
          );
        }
      } else {
        // generic failure case
        final msg = _uploadFailureMessage(uploadResult);
        if (context.mounted) {
          _showUploadError(context, msg, duration: const Duration(seconds: 3));
        }
        await updateSyncStatus(false, runsToUpload);
      }
    } finally {
      _setUploading(false);
      notifyListeners();
    }
  }

  /// Shows the shared success style after the caller checks context.mounted.
  void _showUploadSuccess(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.fixed,
        backgroundColor: Colors.green[800],
      ),
    );
  }

  /// Shows the shared error style after the caller checks context.mounted.
  void _showUploadError(
    BuildContext context,
    String message, {
    required Duration duration,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textAlign: TextAlign.center),
        duration: duration,
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  /// Maps an upload failure to its existing user-facing message.
  String _uploadFailureMessage(UploadResult uploadResult) {
    return switch (uploadResult.statusCode) {
      UploadResult.invalidEndpoint => UrlRoutes.invalidServerMessage,
      -1 => 'Please provide your credentials in the settings!',
      0 => 'Connection error: Server not reachable.',
      final code => 'Upload failed (Code $code).',
    };
  }

  Future uploadSingles(
    BuildContext context,
    List<Run> runsToUpload,
    Map<String, dynamic> meta, {
    required String urlKey,
  }) async {
    _log.info('Batch was too large. Retrying individual uploads.');

    final failed = <String, String>{};

    for (final run in runsToUpload) {
      final singleJson = _buildJsonWithMetadata([run], meta);

      final singleResult = await makeUploadApiCall(singleJson, urlKey);
      if (!singleResult.success) {
        failed[run.name] = 'Code ${singleResult.statusCode}';
      } else if (!await _saveUploadedStatus([run])) {
        failed[run.name] = 'Sync status could not be saved';
      }
    }

    if (failed.isEmpty) {
      if (context.mounted) {
        _showUploadSuccess(context, 'Upload successful after retry!');
      }
    } else {
      final failedText = failed.entries
          .map((e) => '\n${e.key} (${e.value})')
          .join(', ');
      if (context.mounted) {
        _showUploadError(
          context,
          'Some Uploads failed:$failedText',
          duration: const Duration(seconds: 5),
        );
      }
    }
  }

  Future<bool> _saveUploadedStatus(List<Run> runs) async {
    try {
      await updateSyncStatus(true, runs);
      return true;
    } catch (error) {
      _log.error('Could not save sync status (${error.runtimeType}).');
      return false;
    }
  }

  Future<void> updateSyncStatus(bool uploaded, List<Run> runs) async {
    try {
      for (final run in runs) {
        if (uploaded) {
          final previousStatus = run.isSynced;
          run.isSynced = true;
          try {
            await run.save();
          } catch (_) {
            run.isSynced = previousStatus;
            rethrow;
          }
        }
      }
    } finally {
      notifyListeners();
    }
  }

  Future<UploadResult> makeUploadApiCall(String runsJson, String urlKey) async {
    final urlString = await storage.read(key: urlKey) ?? '';
    final username = await storage.read(key: SettingsKeys.username) ?? '';
    final password = await storage.read(key: SettingsKeys.password) ?? '';

    if (urlString.isEmpty || username.isEmpty || password.isEmpty) {
      _log.warning('Upload needs a server URL and credentials.');
      return UploadResult(false, -1);
    }

    final url = UrlRoutes.httpsEndpoint(urlString);
    if (url == null) return UploadResult(false, UploadResult.invalidEndpoint);

    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = _uploadTimeout;
      return await _sendUpload(
        client,
        url,
        runsJson,
        username,
        password,
      ).timeout(_uploadTimeout);
    } catch (e) {
      _log.error('Upload failed (${e.runtimeType}).');
      return UploadResult(false, 0);
    } finally {
      client?.close(force: true);
    }
  }

  /// Performs one HTTP exchange; the caller owns its deadline and client.
  Future<UploadResult> _sendUpload(
    HttpClient client,
    Uri url,
    String runsJson,
    String username,
    String password,
  ) async {
    final request = await client.postUrl(url);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.contentTypeHeader, 'application/json')
      ..set(
        HttpHeaders.authorizationHeader,
        basicAuthHeaderValue(username, password),
      );
    request.add(utf8.encode(runsJson));

    final response = await request.close();
    await response.transform(utf8.decoder).drain<void>();

    final status = response.statusCode;
    final ok = status >= 200 && status < 300;
    if (!ok) _log.warning('Upload returned HTTP $status.');
    return UploadResult(ok, status);
  }

  void downloadSelectedRuns(
    BuildContext context,
    Set<String> selectedRunIds,
  ) async {
    final downloadRuns = _runsForIds(selectedRunIds);

    try {
      final meta = await DeviceMetaService.getMetaData();

      final jsonString = _buildJsonWithMetadata(downloadRuns, meta);

      if (!context.mounted) return;

      final saved = await FilePicker.platform.saveFile(
        fileName: config.defaultExportFileName,
        bytes: utf8.encode(jsonString),
      );
      if (saved == null || !context.mounted) return;

      showDialog(
        context: context,
        builder:
            (_) => AlertDialog(
              title: Text("Download complete"),
              content: Text("JSON file saved."),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text("OK"),
                ),
              ],
            ),
      );
    } catch (e) {
      _log.error('Could not save export (${e.runtimeType}).');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error saving file. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Forwards the same metadata fields for batch, retry and file exports.
  String _buildJsonWithMetadata(List<Run> runs, Map<String, dynamic> meta) {
    return buildJson(
      runs,
      deviceHash: meta['deviceHash'],
      sendHash: meta['sendHash'],
      sendInfo: meta['sendInfo'],
      model: meta['model'],
      manufacturer: meta['manufacturer'],
      osVersion: meta['osVersion'],
    );
  }

  String buildJson(
    List<Run> downloadRuns, {
    String? deviceHash,
    bool sendHash = false,
    bool sendInfo = false,
    String? model,
    String? manufacturer,
    String? osVersion,
  }) {
    final jsonList = downloadRuns.map((run) => run.toJson()).toList();
    final type = (config.mode == HistoryMode.tracking) ? "runs" : "sessions";
    final payload = <String, dynamic>{
      type: jsonList,
      if (sendHash || sendInfo)
        'deviceInfo': <String, String?>{
          if (sendHash && deviceHash != null) 'deviceHash': deviceHash,
          if (sendInfo) ...{
            'model': model,
            'manufacturer': manufacturer,
            'os': osVersion,
          },
        },
    };

    _log.debug('Prepared ${jsonList.length} $type for transfer.');

    return jsonEncode(payload);
  }
}

// ensure config by type and enable exact referencing across context
class TrackingHistoryProvider extends HistoryProvider {
  TrackingHistoryProvider() : super(config: HistoryConfig.tracking);
}

class LabelingHistoryProvider extends HistoryProvider {
  LabelingHistoryProvider() : super(config: HistoryConfig.labeling);
}
