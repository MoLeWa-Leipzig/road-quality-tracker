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
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'apk_installer.dart';
import 'update_download.dart';
import 'update_release.dart';
import '../utils/app_log.dart';

class AppUpdater {
  static const _log = AppLog('Updates');
  static const _releaseRepository = 'MoLeWa-Leipzig/road-quality-tracker';

  static final updateSupported = _updateSupported();

  static late int currentBuild;
  static late int latestBuild;
  static late int downloadSize;
  static late DateTime updateDate;

  static late String updateUrl;

  static bool? _foundUpdate;
  static DateTime? _foundUpdateAt;

  static Future<void> cleanup() async {
    if (kIsWeb) return;
    try {
      final file = await _updateFile();
      if (await file.exists()) await file.delete();
    } catch (error) {
      _log.warning(
        'Could not remove the cached update (${error.runtimeType}).',
      );
    }
  }

  static Future<File> _updateFile() async {
    final directory = await getTemporaryDirectory();
    return File('${directory.path}/update.apk');
  }

  static bool _updateSupported() {
    if (!kIsWeb && Platform.isAndroid) {
      return true;
    }
    return false;
  }

  static Future<void> handleApkInstall({
    required String localFilePath,
    required BuildContext context,
  }) => const ApkInstaller().install(
    localFilePath: localFilePath,
    context: context,
  );

  static Future<bool?> updateAvailable({
    Duration cacheAge = Duration.zero,
  }) async {
    if (!updateSupported) return false;

    if (_foundUpdate != null &&
        _foundUpdateAt != null &&
        _foundUpdateAt!.add(cacheAge).isAfter(DateTime.now())) {
      return _foundUpdate;
    }

    final url = Uri.parse(
      "https://api.github.com/repos/$_releaseRepository/releases/latest",
    );
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final decoded = await fetchUpdateRelease(
        url,
        userAgent: '$_releaseRepository/${packageInfo.version}',
      );
      if (decoded == null) return null;

      latestBuild = int.parse((decoded["tag_name"] as String).split("+")[1]);
      currentBuild = int.parse(packageInfo.buildNumber);

      _log.debug('Latest build: $latestBuild. Installed build: $currentBuild.');
      _foundUpdateAt = DateTime.now();

      if (latestBuild > currentBuild) {
        final asset = (decoded["assets"] as List<dynamic>).firstWhere(
          (element) => element["name"] == "app-release.apk",
        );
        updateUrl = asset["browser_download_url"];
        downloadSize = asset["size"];
        updateDate = DateTime.parse(asset["updated_at"]);
        return _foundUpdate = true;
      }

      return _foundUpdate = false;
    } on TimeoutException catch (_) {
      _log.warning('Update check timed out.');
      return _foundUpdate = null;
    } catch (e) {
      _log.error('Update check failed (${e.runtimeType}).');
      return _foundUpdate = null;
    }
  }

  static Future<File?> _downloadUpdate(
    String url,
    UpdateDownloadCancellation cancellation,
  ) async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final file = await downloadUpdateApk(
        Uri.parse(url),
        userAgent: '$_releaseRepository/${packageInfo.version}',
        resolveDestination: _updateFile,
        cancellation: cancellation,
      );
      if (file != null) _log.info('Downloaded update saved.');
      return file;
    } on TimeoutException {
      _log.warning('Update download timed out.');
      return null;
    } catch (error) {
      if (cancellation.isCancelled) return null;
      _log.error('Update download failed (${error.runtimeType}).');
      return null;
    }
  }

  static Future<void> showUpdateDialog(BuildContext callerContext) async {
    if (!callerContext.mounted) return;
    final offeredUrl = updateUrl;
    final proceed = await showDialog<bool>(
      context: callerContext,
      builder:
          (context) => AlertDialog(
            title: const Text("Update available!"),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Do you want to download it now?",
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w400,
                    fontSize: 20,
                  ),
                ),
                SizedBox(height: 12),
                Text("Current build: $currentBuild"),
                Text("Latest build: $latestBuild"),
                Text(
                  "Uploaded: ${DateFormat.yMd().add_jms().format(updateDate.toLocal())}",
                ),
                Text(
                  "Download size: ${(downloadSize / 1000000.0).toStringAsFixed(1)} MB",
                ),
              ],
            ),
            actions: [
              TextButton(
                child: Text('Not now'),
                onPressed: () => Navigator.pop(context, false),
              ),
              SizedBox(width: 7),
              ElevatedButton(
                child: Text('Download'),
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
    );

    if (proceed != true || !callerContext.mounted) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!callerContext.mounted) return;
      final file = await showDialog<File>(
        context: callerContext,
        barrierDismissible: false,
        builder: (_) => _UpdateDownloadDialog(url: offeredUrl),
      );
      if (file == null || !callerContext.mounted) return;
      await handleApkInstall(context: callerContext, localFilePath: file.path);
    });
  }
}

class _UpdateDownloadDialog extends StatefulWidget {
  const _UpdateDownloadDialog({required this.url});

  final String url;

  @override
  State<_UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<_UpdateDownloadDialog> {
  final _cancellation = UpdateDownloadCancellation();
  bool _downloading = true;
  File? _downloadedFile;

  @override
  void initState() {
    super.initState();
    unawaited(_startDownload());
  }

  Future<void> _startDownload() async {
    final file = await AppUpdater._downloadUpdate(widget.url, _cancellation);
    if (!mounted || _cancellation.isCancelled) return;
    setState(() {
      _downloadedFile = file;
      _downloading = false;
    });
  }

  @override
  void dispose() {
    _cancellation.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _downloadedFile;
    final dialog = AlertDialog(
      title: const Text('App update'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 20),
          if (_downloading) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 30),
            const Text('Downloading package..'),
          ] else if (file == null)
            const Text('Download failed. Please try again.')
          else
            const Text('Download successful.'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _downloading ? null : () => Navigator.pop(context, file),
          child: Text(
            !_downloading && file == null ? 'Close' : 'Install update',
          ),
        ),
      ],
    );
    return PopScope<File>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cancellation.cancel();
      },
      child: dialog,
    );
  }
}
