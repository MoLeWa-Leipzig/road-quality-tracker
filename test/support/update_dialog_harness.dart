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

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:road_quality_tracker/services/version_update.dart';

import 'http_fixture.dart';
import 'ui_harness.dart';

class UpdateReply extends FixtureResponse {
  UpdateReply(super.statusCode);
  @override
  HttpConnectionInfo? get connectionInfo => null;
}

class _UpdateRequest extends FixtureRequest {
  final Completer<HttpClientResponse> reply;
  _UpdateRequest(Uri url, this.reply) : super(url, 500);
  @override
  Future<HttpClientResponse> close() => reply.future;
}

class UpdateHttpClient extends HttpFixture {
  final reply = Completer<HttpClientResponse>();
  int downloads = 0;
  final closes = <bool>[];

  @override
  void close({bool force = false}) => closes.add(force);
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    expect(url, Uri.parse('https://updates.invalid/update.apk'));
    downloads++;
    return _UpdateRequest(url, reply);
  }

  void finish({int status = 500}) {
    if (!reply.isCompleted) reply.complete(UpdateReply(status));
  }
}

class _UpdateOverrides extends HttpOverrides {
  final UpdateHttpClient client;
  _UpdateOverrides(this.client);
  @override
  HttpClient createHttpClient(SecurityContext? context) => client;
}

class UpdateDialogHarness {
  final visible = ValueNotifier(true);
  final client = UpdateHttpClient();
  late BuildContext caller;

  Future<void> open(WidgetTester tester) async {
    await configureView(tester);
    PackageInfo.setMockInitialValues(
      appName: 'Synthetic app',
      packageName: 'updates.invalid',
      version: '1.0.0',
      buildNumber: '11',
      buildSignature: '',
    );
    AppUpdater.currentBuild = 11;
    AppUpdater.latestBuild = 12;
    AppUpdater.downloadSize = 1000000;
    AppUpdater.updateDate = DateTime.utc(2026, 1, 15, 12);
    AppUpdater.updateUrl = 'https://updates.invalid/update.apk';
    final previous = HttpOverrides.current;
    HttpOverrides.global = _UpdateOverrides(client);
    addTearDown(() async {
      client.finish();
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      HttpOverrides.global = previous;
      visible.dispose();
    });
    await tester.pumpWidget(
      testApp(
        ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder:
              (_, shown, __) =>
                  shown
                      ? Builder(
                        builder: (context) {
                          caller = context;
                          return const Scaffold(
                            body: Text('Synthetic update caller'),
                          );
                        },
                      )
                      : const Scaffold(body: Text('Replacement page')),
        ),
      ),
    );
  }

  Future<void> show() async => AppUpdater.showUpdateDialog(caller);

  Future<void> removeCaller(WidgetTester tester) async {
    visible.value = false;
    await tester.pump();
    expect(caller.mounted, isFalse);
  }
}
