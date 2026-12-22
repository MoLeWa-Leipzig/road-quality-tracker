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
import 'package:road_quality_tracker/services/url_routes.dart';

void main() {
  test('blank and slash-only server settings keep distinct upload routes', () {
    expect(UrlRoutes.forServer('  \t '), {
      'trackingUrl': '',
      'labelingUrl': '',
    });
    expect(UrlRoutes.forServer(' //// '), {
      'trackingUrl': '/upload',
      'labelingUrl': '/upload-labels',
    });
  });

  test('only an exact trailing tracking suffix is removed, once', () {
    const base = 'https://baseline.invalid/area//north';
    Map<String, String> routes(String raw) => UrlRoutes.build(
      rawInput: raw,
      trackingSuffix: 'v2/track',
      labelingSuffix: 'v2/label',
    );

    expect(routes('  $base/// \t/v2/track////  '), {
      'trackingUrl': '$base/v2/track',
      'labelingUrl': '$base/v2/label',
    });
    expect(routes('$base/v2/track/v2/track/'), {
      'trackingUrl': '$base/v2/track/v2/track',
      'labelingUrl': '$base/v2/track/v2/label',
    });
    expect(routes('$base/v2/tracking///'), {
      'trackingUrl': '$base/v2/tracking/v2/track',
      'labelingUrl': '$base/v2/tracking/v2/label',
    });
  });
}
