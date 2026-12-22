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

import '../utils/app_log.dart';

const _releaseCheckTimeout = Duration(seconds: 10);
const _log = AppLog('Updates');

/// Fetches release metadata within one deadline, including the response body.
Future<Map<String, dynamic>?> fetchUpdateRelease(
  Uri url, {
  required String userAgent,
}) async {
  final client = HttpClient();
  try {
    client.connectionTimeout = _releaseCheckTimeout;
    return await _readUpdateRelease(
      client,
      url,
      userAgent,
    ).timeout(_releaseCheckTimeout);
  } finally {
    client.close(force: true);
  }
}

Future<Map<String, dynamic>?> _readUpdateRelease(
  HttpClient client,
  Uri url,
  String userAgent,
) async {
  final request = await client.getUrl(url);
  request.headers.set(HttpHeaders.userAgentHeader, userAgent);
  final response = await request.close();
  final status = response.statusCode;
  if (status < 200 || status >= 300) {
    _log.warning('Release check failed (HTTP $status).');
    return null;
  }

  final body = await response.transform(utf8.decoder).join();
  return jsonDecode(body) as Map<String, dynamic>;
}
