import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:flics_thing/data/update_service.dart';

void main() {
  test('下载中断后保留进度，重新进入从已有字节续传并完成校验', () async {
    final supportDirectory = await Directory.systemTemp.createTemp(
      'note_update_resume_',
    );
    addTearDown(() => supportDirectory.delete(recursive: true));

    final payload = List<int>.generate(32 * 1024, (index) => index % 251);
    final firstChunkLength = 12 * 1024;
    final checksum = sha256.convert(payload).toString();
    final release = UpdateRelease(
      tag: 'v9.9.9',
      version: '9.9.9',
      title: '9.9.9',
      downloadUrl: Uri.parse('https://example.invalid/update.apk'),
      releaseUrl: Uri.parse('https://example.invalid/release'),
      checksumSha256: checksum,
      assetSize: payload.length,
    );

    final firstClient = _InterruptingRangeClient(
      payload,
      firstChunkLength: firstChunkLength,
    );
    final firstService = GitHubUpdateService(
      client: firstClient,
      androidOverride: true,
      androidSupportDirectory: supportDirectory,
    );
    addTearDown(firstService.dispose);

    final firstProgress = <UpdateDownloadProgress>[];
    await expectLater(
      firstService.downloadUpdate(release, onProgress: firstProgress.add),
      throwsA(isA<UpdateException>()),
    );

    final partFile = await _singleFileWithSuffix(supportDirectory, '.part');
    expect(await partFile.length(), firstChunkLength);

    final secondClient = _InterruptingRangeClient(
      payload,
      firstChunkLength: firstChunkLength,
    );
    final secondService = GitHubUpdateService(
      client: secondClient,
      androidOverride: true,
      androidSupportDirectory: supportDirectory,
    );
    addTearDown(secondService.dispose);

    final restored = await secondService.restoreUpdate(release);
    expect(restored.preparedUpdate, isNull);
    expect(restored.progress?.received, firstChunkLength);
    expect(restored.progress?.total, payload.length);

    final resumedProgress = <UpdateDownloadProgress>[];
    final prepared = await secondService.downloadUpdate(
      release,
      onProgress: resumedProgress.add,
    );

    expect(secondClient.ranges, ['bytes=$firstChunkLength-']);
    expect(secondClient.ifRanges, ['"test-etag"']);
    expect(resumedProgress.first.received, firstChunkLength);
    expect(
      resumedProgress.every(
        (progress) => progress.received >= firstChunkLength,
      ),
      isTrue,
    );
    expect(await File(prepared.payloadPath).length(), payload.length);
    expect(
      sha256.convert(await File(prepared.payloadPath).readAsBytes()).toString(),
      checksum,
    );

    final thirdService = GitHubUpdateService(
      client: _InterruptingRangeClient(
        payload,
        firstChunkLength: firstChunkLength,
      ),
      androidOverride: true,
      androidSupportDirectory: supportDirectory,
    );
    addTearDown(thirdService.dispose);

    final completed = await thirdService.restoreUpdate(release);
    expect(completed.preparedUpdate, isNotNull);
    expect(completed.preparedUpdate?.payloadPath, prepared.payloadPath);
    expect(completed.progress?.fraction, 1);
  });
}

Future<File> _singleFileWithSuffix(Directory root, String suffix) async {
  final matches = <File>[];
  await for (final entity in root.list(recursive: true)) {
    if (entity is File && entity.path.endsWith(suffix)) {
      matches.add(entity);
    }
  }
  return matches.single;
}

class _InterruptingRangeClient extends http.BaseClient {
  _InterruptingRangeClient(this.payload, {required this.firstChunkLength});

  final List<int> payload;
  final int firstChunkLength;
  final List<String?> ranges = [];
  final List<String?> ifRanges = [];
  var _interrupted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final range = request.headers[HttpHeaders.rangeHeader];
    ranges.add(range);
    ifRanges.add(request.headers['if-range']);

    if (range != null) {
      final match = RegExp(r'^bytes=(\d+)-$').firstMatch(range);
      if (match == null) {
        throw StateError('Unexpected range header: $range');
      }
      final start = int.parse(match.group(1)!);
      final body = payload.sublist(start);
      return http.StreamedResponse(
        Stream.value(body),
        HttpStatus.partialContent,
        contentLength: body.length,
        headers: {
          HttpHeaders.contentRangeHeader:
              'bytes $start-${payload.length - 1}/${payload.length}',
          'etag': '"test-etag"',
        },
        request: request,
      );
    }

    if (!_interrupted) {
      _interrupted = true;
      return http.StreamedResponse(
        _interruptedBody(),
        HttpStatus.ok,
        contentLength: payload.length,
        headers: {'etag': '"test-etag"'},
        request: request,
      );
    }

    return http.StreamedResponse(
      Stream.value(payload),
      HttpStatus.ok,
      contentLength: payload.length,
      headers: {'etag': '"test-etag"'},
      request: request,
    );
  }

  Stream<List<int>> _interruptedBody() async* {
    yield payload.sublist(0, firstChunkLength);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    throw const SocketException('connection dropped');
  }
}
