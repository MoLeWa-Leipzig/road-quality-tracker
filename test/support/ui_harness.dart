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

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_test/flutter_test.dart';

export 'test_hive_store.dart';
export 'quiet_logger.dart';
export 'widget_harness.dart';

// Test-only dependencies. Unexpected operations fail rather than silently pass.
class UnusedBackgroundService implements FlutterBackgroundService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(
        'Unexpected native service operation: ${invocation.memberName}',
      );
}

Future<void> configureView(WidgetTester tester) async {
  await tester.runAsync(loadTestFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  expect(
    defaultTargetPlatform,
    TargetPlatform.android,
    reason: 'Pinned Flutter widget-test platform; never change OS platform.',
  );
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void>? _fontsLoaded;

// Use the pinned SDK's Android Material font instead of Flutter's deliberately
// wide Ahem test font. Resolve the SDK from generated local package metadata;
// no machine-specific SDK path or new application asset is committed.
Future<void> loadTestFonts() =>
    _fontsLoaded ??= () async {
      final config =
          jsonDecode(
                await File('.dart_tool/package_config.json').readAsString(),
              )
              as Map;
      final root = Uri.parse(config['flutterRoot'] as String);
      final fontRoot = root.replace(
        path: '${root.path}/bin/cache/artifacts/material_fonts/',
      );
      final loader = FontLoader('Roboto');
      for (final name in [
        'Roboto-Regular.ttf',
        'Roboto-Medium.ttf',
        'Roboto-Bold.ttf',
      ]) {
        loader.addFont(
          File.fromUri(
            fontRoot.resolve(name),
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File.fromUri(
          fontRoot.resolve('MaterialIcons-Regular.otf'),
        ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
      await icons.load();
    }();

Future<void> expectCoreAccessibility(WidgetTester tester) async {
  final failures = <String>[];
  for (final entry
      in {
        'labels': labeledTapTargetGuideline,
        'targets': androidTapTargetGuideline,
        'contrast': textContrastGuideline,
      }.entries) {
    final result = await entry.value.evaluate(tester);
    if (!result.passed) failures.add('${entry.key}: ${result.reason}');
  }
  expect(failures, isEmpty, reason: failures.join('\n'));
}
