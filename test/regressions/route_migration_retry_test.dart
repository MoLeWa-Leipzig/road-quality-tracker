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
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/config_migration_service.dart';

class _MigrationStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> values;
  String? failRead;
  String? failWrite;

  _MigrationStorage(this.values);

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == failRead) throw StateError('Read failed for $key');
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == failWrite) throw StateError('Write failed for $key');
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

void main() {
  const server = 'https://baseline.invalid';
  test(
    'a failed endpoint read leaves both routes and the migration flag untouched',
    () async {
      final storage = _MigrationStorage({'serverUrl': server})
        ..failRead = 'labelingUrl';
      await expectLater(
        ConfigMigrationService(storage).ensureRoutesMigrated(),
        throwsStateError,
      );
      expect(storage.values, {'serverUrl': server});
    },
  );

  test(
    'retry fills the remaining route and preserves an intervening edit',
    () async {
      final storage = _MigrationStorage({
        'serverUrl': server,
        'labelingUrl': '',
      })..failWrite = 'labelingUrl';
      final migration = ConfigMigrationService(storage);
      await expectLater(migration.ensureRoutesMigrated(), throwsStateError);
      expect(storage.values, {
        'serverUrl': server,
        'trackingUrl': '$server/upload',
        'labelingUrl': '',
      });

      storage.values['trackingUrl'] = 'https://override.invalid/custom';
      storage.failWrite = null;
      await migration.ensureRoutesMigrated();
      expect(storage.values, {
        'serverUrl': server,
        'trackingUrl': 'https://override.invalid/custom',
        'labelingUrl': '$server/upload-labels',
        'routesMigratedV1': 'true',
      });
    },
  );

  test(
    'a blank legacy server marks migration complete without filling routes',
    () async {
      final storage = _MigrationStorage({
        'serverUrl': '  ',
        'trackingUrl': 'custom',
      });
      await ConfigMigrationService(storage).ensureRoutesMigrated();
      expect(storage.values, {
        'serverUrl': '  ',
        'trackingUrl': 'custom',
        'routesMigratedV1': 'true',
      });
    },
  );
}
