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

// A transport fixture, not a backend. Unplanned URL/method operations fail closed.
class HttpFixture implements HttpClient {
  HttpFixture({this.status = 200, this.connectionError = false});
  final int status;
  final bool connectionError;
  final requests = <FixtureRequest>[];
  @override
  Duration? connectionTimeout;

  // No sockets are opened; permit normal client cleanup without prescribing it.
  @override
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    if (url.scheme != 'https' ||
        url.host != 'baseline.invalid' ||
        !['/upload', '/upload-labels'].contains(url.path)) {
      throw StateError('Unplanned request: $url');
    }
    final request = FixtureRequest(url, status);
    requests.add(request);
    if (connectionError) {
      throw const SocketException('Synthetic connection failure');
    }
    return request;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(
        'Unexpected HTTP client operation: ${invocation.memberName}',
      );
}

class FixtureRequest implements HttpClientRequest {
  FixtureRequest(this.url, this.status);
  final Uri url;
  final int status;
  @override
  bool followRedirects = true;
  final bytes = <int>[];
  @override
  final FixtureHeaders headers = FixtureHeaders();
  @override
  void add(List<int> data) => bytes.addAll(data);
  @override
  Future<HttpClientResponse> close() async => FixtureResponse(status);
  Map<String, dynamic> get payload =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(
        'Unexpected request operation: ${invocation.memberName}',
      );
}

class FixtureHeaders implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name.toLowerCase()] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(
        'Unexpected header operation: ${invocation.memberName}',
      );
}

class FixtureResponse extends Stream<List<int>> implements HttpClientResponse {
  FixtureResponse(this.statusCode);
  @override
  final int statusCode;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.value(utf8.encode('{}')).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(
        'Unexpected response operation: ${invocation.memberName}',
      );
}
