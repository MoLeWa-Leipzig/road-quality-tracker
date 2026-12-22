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
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/run_history_provider.dart';

import '../support/http_fixture.dart';
import '../support/workflow_harness.dart';

enum _Phase { connection, headers, body, cumulative, none }

class _DeadlineClient extends HttpFixture {
  final _Phase phase;
  final started = Completer<void>();
  final connection = Completer<HttpClientRequest>();
  final response = Completer<HttpClientResponse>();
  final body = StreamController<List<int>>();
  final closes = <bool>[];
  final phases = <String>[];
  late _DeadlineRequest request;

  _DeadlineClient(this.phase);

  void markStarted() {
    if (!started.isCompleted) started.complete();
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    if (url.toString() != 'https://baseline.invalid/upload') {
      throw StateError('Unexpected upload URL');
    }
    request = _DeadlineRequest(url, this);
    requests.add(request);
    phases.add('connection');
    if (phase == _Phase.connection || phase == _Phase.cumulative) {
      markStarted();
      return connection.future;
    }
    if (phase == _Phase.none) markStarted();
    return request;
  }

  @override
  void close({bool force = false}) {
    closes.add(force);
    if (!force) return;
    const error = SocketException('Synthetic forced close');
    if ((phase == _Phase.connection || phase == _Phase.cumulative) &&
        !connection.isCompleted) {
      connection.completeError(error);
    } else if ((phase == _Phase.headers || phase == _Phase.cumulative) &&
        !response.isCompleted) {
      response.completeError(error);
    } else if ((phase == _Phase.body || phase == _Phase.cumulative) &&
        !body.isClosed) {
      body.close();
    }
  }

  void finish() {
    if ((phase == _Phase.connection || phase == _Phase.cumulative) &&
        !connection.isCompleted) {
      connection.complete(request);
    }
    if ((phase == _Phase.headers || phase == _Phase.cumulative) &&
        !response.isCompleted) {
      response.complete(_DeadlineResponse(this));
    }
    if ((phase == _Phase.body || phase == _Phase.cumulative) &&
        !body.isClosed) {
      body.add(utf8.encode('{}'));
      body.close();
    }
  }
}

class _DeadlineRequest extends FixtureRequest {
  final _DeadlineClient owner;
  _DeadlineRequest(Uri url, this.owner) : super(url, 201);

  @override
  Future<HttpClientResponse> close() async {
    owner.phases.add('headers');
    if (owner.phase == _Phase.headers || owner.phase == _Phase.cumulative) {
      owner.markStarted();
      return owner.response.future;
    }
    return _DeadlineResponse(owner);
  }
}

class _DeadlineResponse extends FixtureResponse {
  final _DeadlineClient owner;
  _DeadlineResponse(this.owner) : super(201);

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    owner.phases.add('body');
    if (owner.phase == _Phase.body || owner.phase == _Phase.cumulative) {
      owner.markStarted();
      return owner.body.stream.listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );
    }
    return super.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

void main() {
  final store = TestHiveStore();
  setUp(() async {
    await store.open();
    // Invented credentials and controlled transport; no sockets or server calls.
    FlutterSecureStorage.setMockInitialValues({
      'trackingUrl': 'https://baseline.invalid/upload',
      'username': 'dummy-user',
      'password': 'dummy-pass',
    });
  });
  tearDown(store.close);

  for (final phase in _Phase.values) {
    testWidgets('upload deadline covers ${phase.name}', (tester) async {
      final history = TrackingHistoryProvider();
      final client = _DeadlineClient(phase);
      UploadResult? result;
      final upload = HttpOverrides.runZoned(
        () => history.makeUploadApiCall('{"runs":[]}', 'trackingUrl'),
        createHttpClient: (_) => client,
      ).then((value) {
        result = value;
      });
      try {
        await pumpIo(tester, () => client.started.future);
        if (phase == _Phase.cumulative) {
          await tester.pump(const Duration(seconds: 10));
          client.connection.complete(client.request);
          await tester.pump();
          expect(client.phases, ['connection', 'headers']);
          await tester.pump(const Duration(seconds: 10));
          client.response.complete(_DeadlineResponse(client));
          await tester.pump();
          expect(client.phases, ['connection', 'headers', 'body']);
          await tester.pump(const Duration(seconds: 9));
        } else {
          await tester.pump(const Duration(seconds: 29));
        }
        if (phase != _Phase.none) {
          expect(result, isNull);
          expect(client.closes, isEmpty);
        }
        await tester.pump(const Duration(seconds: 1));
        expect(result, isNotNull);
        expect(result!.success, phase == _Phase.none);
        expect(result!.statusCode, phase == _Phase.none ? 201 : 0);
        expect(client.closes, hasLength(1));
        if (phase != _Phase.none) expect(client.closes.single, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        client.finish();
        await pumpIo(tester, () => upload);
        history.dispose();
      }
    });
  }
}
