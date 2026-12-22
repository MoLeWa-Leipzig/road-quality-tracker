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

import 'package:flutter_test/flutter_test.dart';
import 'package:road_quality_tracker/services/update_download.dart';

import '../support/http_fixture.dart';
import '../support/workflow_harness.dart' show pumpIo;

class _ApkClient extends HttpFixture {
  final response = Completer<HttpClientResponse>();
  final closes = <bool>[];

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _ApkRequest(url, response.future);

  @override
  void close({bool force = false}) => closes.add(force);
}

class _ApkRequest extends FixtureRequest {
  _ApkRequest(Uri url, this.response) : super(url, 200);
  final Future<HttpClientResponse> response;

  @override
  Future<HttpClientResponse> close() => response;
}

class _ApkResponse extends FixtureResponse {
  _ApkResponse(this.bytes) : super(200);
  final Stream<List<int>> bytes;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => bytes.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}

void main() {
  Future<File?> download(
    _ApkClient client,
    Future<File> Function() destination, {
    Duration timeout = const Duration(minutes: 2),
    UpdateDownloadCancellation? cancellation,
  }) => HttpOverrides.runZoned(
    () => downloadUpdateApk(
      Uri.parse('https://updates.invalid/update.apk'),
      userAgent: 'Synthetic updater',
      resolveDestination: destination,
      timeout: timeout,
      cancellation: cancellation,
    ),
    createHttpClient: (_) => client,
  );

  testWidgets('APK request times out and closes its client', (tester) async {
    final client = _ApkClient();
    const timeout = Duration(seconds: 10);
    final result = expectLater(
      download(
        client,
        () async => fail('No file should be opened'),
        timeout: timeout,
      ),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(client.closes, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    await result;
    expect(client.closes, [true]);
    client.response.complete(FixtureResponse(500));
    await tester.pump();
    expect(client.closes, [true]);
  });

  for (final cancel in [false, true]) {
    testWidgets(
      'a late APK body cannot publish a file after ${cancel ? 'cancellation' : 'timeout'}',
      (tester) async {
        final directory = await pumpIo(
          tester,
          () => Directory.systemTemp.createTemp('apk-transfer-test-'),
        );
        addTearDown(() => directory.delete(recursive: true));
        final target = File('${directory.path}/update.apk');
        final client = _ApkClient();
        final cancellation = UpdateDownloadCancellation();
        final listening = Completer<void>();
        final body = StreamController<List<int>>(onListen: listening.complete);
        final transfer = download(
          client,
          () async => target,
          timeout: const Duration(seconds: 10),
          cancellation: cancellation,
        );
        final result = expectLater(
          transfer,
          cancel ? completion(isNull) : throwsA(isA<TimeoutException>()),
        );
        client.response.complete(_ApkResponse(body.stream));
        await pumpIo(tester, () => listening.future);

        if (cancel) {
          cancellation.cancel();
          await tester.pump();
        } else {
          await tester.pump(const Duration(seconds: 10));
        }
        await result;
        expect(client.closes, [true]);

        body.add([1, 2, 3]);
        unawaited(body.close());
        await pumpIo(tester, () async {
          final limit = Stopwatch()..start();
          while (directory.listSync().isNotEmpty &&
              !target.existsSync() &&
              limit.elapsed < const Duration(seconds: 1)) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        });
        expect(directory.listSync(), isEmpty);
      },
    );
  }

  for (final fails in [false, true]) {
    test(
      'APK stream ${fails ? 'failure preserves' : 'success replaces'} the installer file',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'apk-transfer-test-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final target = await File(
          '${directory.path}/update.apk',
        ).writeAsBytes([9]);
        final client = _ApkClient();
        client.response.complete(
          _ApkResponse(() async* {
            yield [1, 2];
            if (fails) {
              throw const SocketException('Synthetic interrupted transfer');
            }
            yield [3];
          }()),
        );

        final transfer = download(client, () async => target);
        if (fails) {
          await expectLater(transfer, throwsA(isA<SocketException>()));
        } else {
          expect((await transfer)?.path, target.path);
        }
        expect(await target.readAsBytes(), fails ? [9] : [1, 2, 3]);
        expect(await directory.list().map((entry) => entry.path).toList(), [
          target.path,
        ]);
        expect(client.closes, [true]);
      },
    );
  }
}
