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
import 'package:road_quality_tracker/models/run.dart';

import '../support/fixtures.dart';

void main() {
  test('run duration text retains second, minute and hour boundaries', () {
    final expected = {
      -1: '-1s',
      0: '0s',
      59: '59s',
      60: '1m 00s',
      61: '1m 01s',
      3599: '59m 59s',
      3600: '1h 00m 00s',
      3661: '1h 01m 01s',
      90061: '25h 01m 01s',
    };
    for (final entry in expected.entries) {
      final run = trackingFixture();
      run.endTime = run.startTime.add(Duration(seconds: entry.key));
      expect(run.getFormattedDuration(), entry.value);
    }
  });

  test('duration display uses the last point without saving an end time', () {
    for (final run in [trackingFixture(), labelingFixture()]) {
      run.endTime = null;
      expect(run.getFormattedDuration(), '2s');
      expect(run.endTime, isNull);

      run.setEndTime();
      expect(run.endTime, fixtureTime.add(const Duration(seconds: 2)));

      final explicitEnd = fixtureTime.add(const Duration(minutes: 1));
      run.endTime = explicitEnd;
      expect(run.getFormattedDuration(), '1m 00s');
      expect(run.endTime, explicitEnd);
    }
  });

  test(
    'an unfinished empty record displays zero without setting an end time',
    () {
      for (final run in [
        Run.createTracking(fixtureTime, 'Bike'),
        Run.createLabeling(fixtureTime),
      ]) {
        expect(run.getFormattedDuration(), '0s');
        expect(run.endTime, isNull);
      }
    },
  );
}
