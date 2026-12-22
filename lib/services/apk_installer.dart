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

import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../utils/app_log.dart';
import '../widgets/install_permission_dialog.dart';

class ApkInstallPlatform {
  const ApkInstallPlatform();

  bool get isAndroid => Platform.isAndroid;

  Future<bool> hasInstallPermission() =>
      Permission.requestInstallPackages.isGranted;

  Future<PermissionStatus> requestInstallPermission() =>
      Permission.requestInstallPackages.request();

  Future<String> packageName() async =>
      (await PackageInfo.fromPlatform()).packageName;

  void openFile(String path) {
    OpenFile.open(path);
  }

  VoidCallback settingsAction(String packageName) {
    final intent = AndroidIntent(
      action: 'android.settings.MANAGE_UNKNOWN_APP_SOURCES',
      data: 'package:$packageName',
      flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
    );
    return intent.launch;
  }
}

class ApkInstaller {
  static const _log = AppLog('ApkInstaller');

  final ApkInstallPlatform platform;

  const ApkInstaller({this.platform = const ApkInstallPlatform()});

  Future<void> install({
    required String localFilePath,
    required BuildContext context,
  }) async {
    if (!platform.isAndroid) {
      _log.warning('APK installation is only supported on Android.');
      return;
    }

    if (!context.mounted) return;
    final granted = await platform.hasInstallPermission();
    if (!context.mounted) return;
    if (granted) {
      platform.openFile(localFilePath);
      return;
    }

    final status = await platform.requestInstallPermission();
    if (!context.mounted) return;
    if (status.isGranted) {
      platform.openFile(localFilePath);
      return;
    }

    final packageName = await platform.packageName();
    if (!context.mounted) return;
    final openSettings = platform.settingsAction(packageName);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (_) => InstallPermissionDialog(onOpenSettings: openSettings),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}
