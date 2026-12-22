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
import 'package:permission_handler/permission_handler.dart';

import '../support/apk_installer_harness.dart';

void main() {
  testWidgets('installer stale entry makes no permission request', (
    tester,
  ) async {
    final host = ApkInstallerHarness();
    await host.open(tester);
    await host.remove(tester);
    final result = host.install();
    await tester.pump();
    expect(host.platform.calls, isEmpty);
    await result;
    expect(tester.takeException(), isNull);
  });

  for (final removed in [false, true]) {
    testWidgets(
      'installer granted status with ${removed ? "removed" : "mounted"} caller',
      (tester) async {
        final host = ApkInstallerHarness();
        await host.open(tester);
        final result = host.install();
        expect(host.platform.calls, ['status']);
        if (removed) await host.remove(tester);
        host.platform.status.complete(true);
        await tester.pump();
        expect(
          host.platform.calls,
          removed ? ['status'] : ['status', 'open:synthetic-update.apk'],
        );
        await result;
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('installer denied status after removal requests nothing else', (
    tester,
  ) async {
    final host = ApkInstallerHarness();
    await host.open(tester);
    final result = host.install();
    expect(host.platform.calls, ['status']);
    await host.remove(tester);
    host.platform.status.complete(false);
    await tester.pump();
    expect(host.platform.calls, ['status']);
    await result;
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    'mounted granted',
    'removed granted',
    'removed denied',
  ]) {
    testWidgets('installer requested permission $scenario', (tester) async {
      final host = ApkInstallerHarness();
      await host.open(tester);
      final result = host.install();
      host.platform.status.complete(false);
      await tester.pump();
      expect(host.platform.calls, ['status', 'request']);
      final removed = scenario.startsWith('removed');
      if (removed) await host.remove(tester);
      host.platform.request.complete(
        scenario.endsWith('granted')
            ? PermissionStatus.granted
            : PermissionStatus.denied,
      );
      await tester.pump();
      expect(
        host.platform.calls,
        removed
            ? ['status', 'request']
            : ['status', 'request', 'open:synthetic-update.apk'],
      );
      await result;
      expect(tester.takeException(), isNull);
    });
  }
}
