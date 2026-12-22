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
import 'package:road_quality_tracker/services/url_routes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'base, trailing slash and legacy route derive both upload endpoints',
    () {
      for (final raw in [
        'https://baseline.invalid',
        ' https://baseline.invalid/// ',
        'https://baseline.invalid/upload/',
      ]) {
        expect(
          UrlRoutes.build(
            rawInput: raw,
            trackingSuffix: 'upload',
            labelingSuffix: 'upload-labels',
          ),
          {
            'trackingUrl': 'https://baseline.invalid/upload',
            'labelingUrl': 'https://baseline.invalid/upload-labels',
          },
        );
      }
      expect(
        UrlRoutes.build(
          rawInput: ' ',
          trackingSuffix: 'upload',
          labelingSuffix: 'upload-labels',
        ),
        {'trackingUrl': '', 'labelingUrl': ''},
      );
    },
  );

  test(
    'migration preserves configured endpoint and fills missing route',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'serverUrl': 'https://baseline.invalid/upload',
        'trackingUrl': 'https://override.invalid/custom',
      });
      await ConfigMigrationService(storage).ensureRoutesMigrated();
      expect(await storage.readAll(), {
        'serverUrl': 'https://baseline.invalid/upload',
        'trackingUrl': 'https://override.invalid/custom',
        'labelingUrl': 'https://baseline.invalid/upload-labels',
        'routesMigratedV1': 'true',
      });
    },
  );

  test(
    'repeating migration is harmless and leaves later settings untouched',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'serverUrl': 'https://baseline.invalid',
      });
      final migration = ConfigMigrationService(storage);
      await migration.ensureRoutesMigrated();
      await storage.write(
        key: 'labelingUrl',
        value: 'https://override.invalid/new',
      );
      final before = await storage.readAll();
      await migration.ensureRoutesMigrated();
      expect(await storage.readAll(), before);
    },
  );
}
