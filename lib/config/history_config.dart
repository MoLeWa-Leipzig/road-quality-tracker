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

import 'settings_keys.dart';
import '../models/run.dart';

enum HistoryMode { tracking, labeling }

class HistoryConfig {
  final HistoryMode mode;
  final String boxName;
  final String urlKey;
  final String apiSuffix;
  final String defaultExportFileName;
  final bool Function(Run) belongs;

  HistoryConfig({
    required this.mode,
    required this.boxName,
    required this.urlKey,
    required this.apiSuffix,
    required this.defaultExportFileName,
    required this.belongs,
  });

  static final tracking = HistoryConfig(
    mode: HistoryMode.tracking,
    boxName: 'runs',
    urlKey: SettingsKeys.trackingUrl,
    apiSuffix: 'upload',
    defaultExportFileName: 'tracking_runs.json',
    belongs: (r) => r.isTracking,
  );

  static final labeling = HistoryConfig(
    mode: HistoryMode.labeling,
    boxName: 'sessions',
    urlKey: SettingsKeys.labelingUrl,
    apiSuffix: 'upload-labels',
    defaultExportFileName: 'labeling_sessions.json',
    belongs: (r) => r.isLabeling,
  );
}
