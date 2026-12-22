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

import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/update_release.dart';

import '../support/http_fixture.dart';

final _releaseUrl = Uri.parse('https://updates.invalid/releases/latest');

class _ReleaseClient extends HttpFixture {
  final reply = Completer<HttpClientResponse>();
  final closes = <bool>[];

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    expect(url, _releaseUrl);
    final request = _ReleaseRequest(url, reply.future);
    requests.add(request);
    return request;
  }

  @override
  void close({bool force = false}) => closes.add(force);
}

class _ReleaseRequest extends FixtureRequest {
  _ReleaseRequest(Uri url, this.reply) : super(url, 200);
  final Future<HttpClientResponse> reply;

  @override
  Future<HttpClientResponse> close() => reply;
}

class _ReleaseResponse extends FixtureResponse {
  _ReleaseResponse(super.statusCode, this.body);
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

void main() {
  Future<Map<String, dynamic>?> fetch(_ReleaseClient client) =>
      HttpOverrides.runZoned(
        () => fetchUpdateRelease(_releaseUrl, userAgent: 'Synthetic updater'),
        createHttpClient: (_) => client,
      );

  testWidgets('release body uses the time remaining after the headers', (
    tester,
  ) async {
    final client = _ReleaseClient();
    final body = StreamController<List<int>>();
    final result = expectLater(fetch(client), throwsA(isA<TimeoutException>()));
    await tester.pump();
    expect(client.connectionTimeout, const Duration(seconds: 10));

    await tester.pump(const Duration(seconds: 6));
    client.reply.complete(_ReleaseResponse(200, body.stream));
    await tester.pump();
    expect(body.hasListener, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(client.closes, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await result;
    expect(client.closes, [true]);
    body.add(utf8.encode('{"tag_name":"v1.0.0+12"}'));
    unawaited(body.close());
    await tester.pump();
    expect(client.closes, [true]);
  });

  test(
    'successful release metadata is decoded and its client is closed',
    () async {
      final client = _ReleaseClient();
      client.reply.complete(
        _ReleaseResponse(
          200,
          Stream.value(utf8.encode('{"tag_name":"v1.0.0+12"}')),
        ),
      );

      expect(await fetch(client), {'tag_name': 'v1.0.0+12'});
      expect(
        client.requests.single.headers.values['user-agent'],
        'Synthetic updater',
      );
      expect(client.closes, [true]);
    },
  );

  test('HTTP 400 closes the client without reading release metadata', () async {
    final client = _ReleaseClient();
    final body = StreamController<List<int>>();
    client.reply.complete(_ReleaseResponse(400, body.stream));

    expect(await fetch(client), isNull);
    expect(body.hasListener, isFalse);
    expect(client.closes, [true]);
    unawaited(body.close());
  });
}
