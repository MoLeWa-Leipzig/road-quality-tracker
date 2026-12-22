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

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/test_hive_store.dart';
import '../support/http_fixture.dart';

class _Client extends HttpFixture {
  _Client({required super.connectionError});
  bool closed = false;
  @override
  void close({bool force = false}) => closed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = TestHiveStore();
  setUp(store.open);
  tearDown(store.close);
  for (final error in [false, true]) {
    test(
      'upload releases its client after ${error ? "a transport error" : "success"}',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'trackingUrl': 'https://baseline.invalid/upload',
          'username': 'u',
          'password': 'p',
        });
        final history = TrackingHistoryProvider();
        addTearDown(history.dispose);
        final client = _Client(connectionError: error);
        final result = await HttpOverrides.runZoned(
          () => history.makeUploadApiCall('{"runs":[]}', 'trackingUrl'),
          createHttpClient: (_) => client,
        );
        expect(result.success, !error);
        if (!error) expect(client.requests.single.followRedirects, isFalse);
        expect(result.statusCode, error ? 0 : 200);
        expect(client.closed, isTrue);
      },
    );
  }
}
