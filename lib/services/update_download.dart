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

import '../utils/app_log.dart';

const _log = AppLog('Updates');

class UpdateDownloadCancellation {
  final _signal = Completer<void>();

  bool get isCancelled => _signal.isCompleted;

  void cancel() {
    if (!isCancelled) _signal.complete();
  }
}

/// Downloads a complete APK before replacing the file offered for installation.
Future<File?> downloadUpdateApk(
  Uri url, {
  required String userAgent,
  required Future<File> Function() resolveDestination,
  Duration timeout = const Duration(minutes: 2),
  UpdateDownloadCancellation? cancellation,
}) async {
  if (cancellation?.isCancelled == true) return null;

  final client = HttpClient();
  Directory? stagingDirectory;
  var timedOut = false;
  bool isAbandoned() => timedOut || cancellation?.isCancelled == true;

  Future<({File partial, File destination})?> receiveApk() async {
    client.connectionTimeout = timeout;
    final request = await client.getUrl(url);
    if (isAbandoned()) return null;
    request.headers.set(HttpHeaders.userAgentHeader, userAgent);
    final response = await request.close();
    if (isAbandoned()) return null;
    if (response.statusCode != HttpStatus.ok) {
      _log.warning('Update download returned HTTP ${response.statusCode}.');
      return null;
    }

    final destination = await resolveDestination();
    if (isAbandoned()) return null;
    final staging = await destination.parent.createTemp('update-');
    stagingDirectory = staging;
    if (isAbandoned()) return null;
    final partial = File('${staging.path}/update.apk');
    final output = await partial.open(mode: FileMode.write);
    try {
      if (isAbandoned()) return null;
      await for (final bytes in response) {
        if (isAbandoned()) return null;
        await output.writeFrom(bytes);
      }
    } finally {
      await output.close();
    }
    return (partial: partial, destination: destination);
  }

  Future<void> removeStagingDirectory() async {
    try {
      await stagingDirectory?.delete(recursive: true);
    } catch (error) {
      _log.warning('Could not remove partial update (${error.runtimeType}).');
    }
  }

  final transfer = receiveApk();
  final result =
      cancellation == null
          ? transfer
          : Future.any([
            transfer,
            cancellation._signal.future.then((_) => null),
          ]);
  try {
    final downloaded = await result.timeout(
      timeout,
      onTimeout: () {
        timedOut = true;
        throw TimeoutException('Update download timed out.', timeout);
      },
    );
    if (downloaded == null || isAbandoned()) return null;
    return await downloaded.partial.rename(downloaded.destination.path);
  } finally {
    client.close(force: true);
    if (isAbandoned()) {
      // Closing the client stops the network stream. Let any outstanding file
      // operation finish before removing the partial file.
      unawaited(
        transfer
            .then<void>((_) {}, onError: (Object _) {})
            .whenComplete(removeStagingDirectory),
      );
    } else {
      await removeStagingDirectory();
    }
  }
}
