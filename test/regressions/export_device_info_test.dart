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

import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/test_hive_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);

  test(
    'tracking exports honor the hash and device details settings independently',
    () {
      final history = TrackingHistoryProvider();
      addTearDown(history.dispose);
      String export({bool hash = false, bool details = false}) =>
          history.buildJson(
            [],
            sendHash: hash,
            sendInfo: details,
            deviceHash: 'sample',
            model: 'M1',
            manufacturer: 'Maker',
            osVersion: 'OS 1',
          );

      expect(export(), '{"runs":[]}');
      expect(
        export(hash: true),
        '{"runs":[],"deviceInfo":{"deviceHash":"sample"}}',
      );
      expect(
        export(details: true),
        '{"runs":[],"deviceInfo":{"model":"M1","manufacturer":"Maker","os":"OS 1"}}',
      );
      expect(
        export(hash: true, details: true),
        '{"runs":[],"deviceInfo":{"deviceHash":"sample","model":"M1","manufacturer":"Maker","os":"OS 1"}}',
      );
    },
  );

  test(
    'labeling exports retain the wire format for unavailable device values',
    () {
      final history = LabelingHistoryProvider();
      addTearDown(history.dispose);

      expect(
        history.buildJson([], sendHash: true),
        '{"sessions":[],"deviceInfo":{}}',
      );
      expect(
        history.buildJson([], sendHash: true, sendInfo: true),
        '{"sessions":[],"deviceInfo":{"model":null,"manufacturer":null,"os":null}}',
      );
    },
  );
}
