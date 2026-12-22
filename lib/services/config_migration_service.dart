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

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'url_routes.dart';
import '../config/settings_keys.dart';

class ConfigMigrationService {
  final FlutterSecureStorage storage;
  static const _migrateFlag = 'routesMigratedV1';

  ConfigMigrationService(this.storage);

  Future<void> ensureRoutesMigrated() async {
    final already = await storage.read(key: _migrateFlag) == 'true';
    if (already) return;

    final serverUrl = await storage.read(key: SettingsKeys.serverUrl);
    if (serverUrl != null && serverUrl.trim().isNotEmpty) {
      await _fillMissingRoutes(serverUrl);
    }
    await storage.write(key: _migrateFlag, value: 'true');
  }

  Future<void> _fillMissingRoutes(String serverUrl) async {
    final routes = UrlRoutes.forServer(serverUrl);

    // Finish both reads before writing so a failed read leaves storage untouched.
    final missing = <MapEntry<String, String>>[];
    for (final route in routes.entries) {
      final existing = await storage.read(key: route.key);
      if (existing == null || existing.isEmpty) missing.add(route);
    }
    for (final route in missing) {
      await storage.write(key: route.key, value: route.value);
    }
  }
}
