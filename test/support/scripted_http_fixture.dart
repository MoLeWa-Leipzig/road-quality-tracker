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

import 'http_fixture.dart';

// Controlled transport only. No sockets or service guarantees.
class ScriptedHttpFixture extends HttpFixture {
  ScriptedHttpFixture(this.statuses, {this.responseGate});
  final List<int> statuses;
  final Completer<void>? responseGate;
  final requestStarted = Completer<void>();

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    if (url.scheme != 'https' ||
        url.host != 'baseline.invalid' ||
        !['/upload', '/upload-labels'].contains(url.path)) {
      throw StateError('Unplanned request: $url');
    }
    if (requests.length >= statuses.length) {
      throw StateError('Unplanned extra request');
    }
    final request = _ScriptedRequest(
      url,
      statuses[requests.length],
      responseGate,
    );
    requests.add(request);
    return request
      ..onClose = () {
        if (!requestStarted.isCompleted) requestStarted.complete();
      };
  }
}

class _ScriptedRequest extends FixtureRequest {
  _ScriptedRequest(super.url, super.status, this.gate);
  final Completer<void>? gate;
  void Function()? onClose;

  @override
  Future<HttpClientResponse> close() async {
    onClose?.call();
    if (gate != null) await gate!.future;
    return FixtureResponse(status);
  }
}
