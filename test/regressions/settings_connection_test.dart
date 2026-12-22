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
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/pages/settings_page.dart';

import '../support/http_fixture.dart';
import '../support/workflow_harness.dart';

class _Response extends FixtureResponse {
  _Response(super.statusCode);
  @override
  HttpConnectionInfo? get connectionInfo => null;
}

class _StreamingResponse extends _Response {
  _StreamingResponse(this.body) : super(200);
  final Stream<List<int>> body;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => body.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}

class _Request extends FixtureRequest {
  _Request(super.url, super.status, this.pending);
  final Completer<HttpClientResponse>? pending;
  @override
  Future<HttpClientResponse> close() async =>
      pending == null ? _Response(status) : pending!.future;
}

class _Client extends HttpFixture {
  _Client({super.status, super.connectionError, this.pending});
  final Completer<HttpClientResponse>? pending;
  final closes = <bool>[];
  bool get closed => closes.isNotEmpty;
  @override
  void close({bool force = false}) => closes.add(force);
  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    if (connectionError) throw const SocketException('Synthetic failure');
    final request = _Request(url, status, pending);
    requests.add(request);
    return request;
  }
}

void main() {
  Future<void> open(
    WidgetTester tester, {
    String server = 'https://baseline.invalid',
    String password = 'p',
  }) async {
    await configureView(tester);
    WorkflowInputs().install();
    FlutterSecureStorage.setMockInitialValues({
      'serverUrl': server,
      'username': 'u',
      'password': password,
      'deviceHash': 'synthetic-device',
      'deviceHashVersion2': 'true',
    });
    await tester.pumpWidget(testApp(SettingsPage(logger: QuietLogger())));
    await tester.pumpAndSettle();
  }

  Future<void> connect(WidgetTester tester, _Client client) async {
    final button = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('Check connection'),
        matching: find.byWidgetPredicate((w) => w is TextButton),
      ),
    );
    HttpOverrides.runZoned<void>(
      button.onPressed!,
      createHttpClient: (_) => client,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  for (final status in [200, 204, 300, 400, 500]) {
    testWidgets('connection status $status reports its actual outcome', (
      tester,
    ) async {
      await open(tester);
      final client = _Client(status: status);
      await connect(tester, client);
      expect(
        find.text(
          status < 300
              ? 'Connection successful.'
              : 'Connection could not be established. (Code: $status)',
        ),
        findsOneWidget,
      );
      expect(client.closed, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('a connection failure closes its client and shows an error', (
    tester,
  ) async {
    await open(tester);
    final client = _Client(connectionError: true);
    await connect(tester, client);
    expect(find.text('Connection could not be established.'), findsOneWidget);
    expect(client.closed, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
    'leaving settings before a reply ignores the result and closes the client',
    (tester) async {
      await open(tester);
      final pending = Completer<HttpClientResponse>();
      final client = _Client(pending: pending);
      await connect(tester, client);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(client.closes, [true]);
      pending.complete(_Response(200));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(client.closes, [true]);
    },
  );

  for (final stallInBody in [false, true]) {
    testWidgets(
      'connection check times out while waiting for ${stallInBody ? 'body' : 'headers'}',
      (tester) async {
        await open(tester);
        final headers = Completer<HttpClientResponse>();
        final body = StreamController<List<int>>();
        final client = _Client(pending: headers);
        await connect(tester, client);

        const message = 'Connection check timed out. Please try again.';
        expect(client.connectionTimeout, const Duration(seconds: 30));
        await tester.pump(const Duration(seconds: 20));
        if (stallInBody) {
          headers.complete(_StreamingResponse(body.stream));
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 9));
        expect(find.text(message), findsNothing);
        expect(client.closed, isFalse);

        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        expect(client.closes, [true]);

        if (stallInBody) {
          unawaited(body.close());
        } else {
          headers.complete(_Response(200));
        }
        await tester.pump();
        expect(find.text('Connection successful.'), findsNothing);

        final retry = _Client();
        await connect(tester, retry);
        expect(retry.requests, hasLength(1));
        expect(retry.closes, [true]);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('the connection check sends an empty labeling batch', (
    tester,
  ) async {
    await open(tester, server: 'https://baseline.invalid:8443/api/upload/');
    final client = _Client();
    await connect(tester, client);
    final request = client.requests.single;
    expect(
      request.url.toString(),
      'https://baseline.invalid:8443/api/upload-labels',
    );
    expect(request.followRedirects, isFalse);
    expect(request.payload, {'sessions': []});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('invalid or insecure server URLs send no connection request', (
    tester,
  ) async {
    await open(tester);
    final client = _Client();
    for (final server in [
      'http://baseline.invalid',
      'https:///api',
      'https://[invalid',
    ]) {
      final field = find.widgetWithText(TextFormField, 'Server URL');
      await tester.enterText(field, server);
      await connect(tester, client);
      expect(client.requests, isEmpty, reason: server);
      expect(find.textContaining('HTTPS'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('missing credentials send no connection request', (tester) async {
    await open(tester, password: '');
    final client = _Client();
    await connect(tester, client);
    expect(client.requests, isEmpty);
    expect(
      find.text('Please fill out all credentials before connecting.'),
      findsOneWidget,
    );
  });
}
