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

import '../config/history_config.dart';
import '../config/settings_keys.dart';

class UrlRoutes {
  static const invalidServerMessage =
      'Enter a valid HTTPS server URL in Settings.';

  static Uri? httpsEndpoint(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.host.contains('%') ||
        uri.userInfo.isNotEmpty ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return uri;
  }

  /// Builds tracking and labeling upload URLs using the configured API suffixes.
  static Map<String, String> forServer(String serverUrl) {
    return build(
      rawInput: serverUrl,
      trackingSuffix: HistoryConfig.tracking.apiSuffix,
      labelingSuffix: HistoryConfig.labeling.apiSuffix,
    );
  }

  static String _trimEndSlashes(String value) {
    var end = value.length;
    while (end > 0 && value[end - 1] == '/') {
      end--;
    }
    return value.substring(0, end);
  }

  /// Returns {'trackingUrl': ..., 'labelingUrl': ...}
  static Map<String, String> build({
    required String rawInput,
    required String trackingSuffix,
    required String labelingSuffix,
  }) {
    var base = rawInput.trim();
    if (base.isEmpty) {
      return {SettingsKeys.trackingUrl: '', SettingsKeys.labelingUrl: ''};
    }
    base = _trimEndSlashes(base);

    final legacyTail = '/$trackingSuffix';
    if (base.endsWith(legacyTail)) {
      base = _trimEndSlashes(
        base.substring(0, base.length - legacyTail.length).trimRight(),
      );
    }

    return {
      SettingsKeys.trackingUrl: '$base/$trackingSuffix',
      SettingsKeys.labelingUrl: '$base/$labelingSuffix',
    };
  }
}
