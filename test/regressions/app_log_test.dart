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

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/utils/app_log.dart';

void main() {
  test('developer console includes the severity and component', () {
    final originalDebugPrint = debugPrint;
    addTearDown(() => debugPrint = originalDebugPrint);
    final messages = <String?>[];
    debugPrint = (message, {wrapWidth}) => messages.add(message);

    const log = AppLog('Settings');
    log.debug('Checking server connection.');
    log.info('Settings saved.');
    log.warning('Server rejected the connection check.');
    log.error('Could not save settings.');

    expect(messages, [
      '[DEBUG] [Settings] Checking server connection.',
      '[INFO] [Settings] Settings saved.',
      '[WARN] [Settings] Server rejected the connection check.',
      '[ERROR] [Settings] Could not save settings.',
    ]);
  });
}
