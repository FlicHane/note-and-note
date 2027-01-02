import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_version.dart';

const _updateChannel = MethodChannel('note_and_note/update');
const _windowsAssetName = 'Note-and-Note-Windows.zip';
const _androidAssetName = 'Note-and-Note-Android.apk';
const _androidUpdatesDirectoryName = 'updates';
const _windowsUpdatesDirectoryName = 'note_and_note_updates';
const _downloadStateFileName = 'state.json';
const _androidDownloadProxyPrefix = 'https://ghproxy.net/';

enum UpdateInstallOutcome { restarting, installerOpened, permissionRequired }

class UpdateDownloadProgress {
  const UpdateDownloadProgress({required this.received, this.total});

  final int received;
  final int? total;

  double? get fraction {
    final bytes = total;
    if (bytes == null || bytes <= 0) {
      return null;
    }
    return (received / bytes).clamp(0, 1).toDouble();
  }
}

class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch);

  factory AppVersion.parse(String raw) {
    final match = RegExp(
      r'^v?(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$',
    ).firstMatch(raw.trim());
    if (match == null) {
      throw FormatException('无法识别版本号：$raw');
    }
    return AppVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  final int major;
  final int minor;
  final int patch;

  @override
  int compareTo(AppVersion other) {
    final majorResult = major.compareTo(other.major);
    if (majorResult != 0) {
      return majorResult;
    }
    final minorResult = minor.compareTo(other.minor);
    if (minorResult != 0) {
      return minorResult;
    }
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

class UpdateRelease {
  const UpdateRelease({
    required this.tag,
    required this.version,
    required this.title,
    required this.downloadUrl,
    required this.releaseUrl,
    this.checksumUrl,
    this.checksumSha256,
    this.assetSize,
  });

  final String tag;
  final String version;
  final String title;
  final Uri downloadUrl;
  final Uri releaseUrl;
  final Uri? checksumUrl;
  final String? checksumSha256;
  final int? assetSize;
}

class UpdateCheckResult {
  const UpdateCheckResult({required this.currentVersion, this.release});

  final String currentVersion;
  final UpdateRelease? release;

  bool get hasUpdate => release != null;
}

class PreparedUpdate {
  const PreparedUpdate({
    required this.release,
    required this.payloadPath,
    required this.fileName,
  });

  final UpdateRelease release;
  final String payloadPath;
  final String fileName;
}

class UpdateRestoreResult {
  const UpdateRestoreResult({this.preparedUpdate, this.progress});

  final PreparedUpdate? preparedUpdate;
  final UpdateDownloadProgress? progress;
}

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _DownloadRecord {
  const _DownloadRecord({
    required this.tag,
    required this.version,
    required this.downloadUrl,
    required this.expectedSize,
    required this.totalBytes,
    required this.sha256,
    this.etag,
    this.lastModified,
  });

  factory _DownloadRecord.fromJson(Map<String, dynamic> json) {
    final tag = json['tag'];
    final version = json['version'];
    final downloadUrl = json['downloadUrl'];
    final expectedSize = json['expectedSize'];
    final totalBytes = json['totalBytes'];
    final sha256 = json['sha256'];
    final etag = json['etag'];
    final lastModified = json['lastModified'];
    if (tag is! String ||
        version is! String ||
        downloadUrl is! String ||
        sha256 is! String) {
      throw const FormatException('Invalid update state');
    }
    return _DownloadRecord(
      tag: tag,
      version: version,
      downloadUrl: downloadUrl,
      expectedSize: expectedSize is int ? expectedSize : null,
      totalBytes: totalBytes is int ? totalBytes : null,
      sha256: sha256,
      etag: etag is String ? etag : null,
      lastModified: lastModified is String ? lastModified : null,
    );
  }

  final String tag;
  final String version;
  final String downloadUrl;
  final int? expectedSize;
  final int? totalBytes;
  final String sha256;
  final String? etag;
  final String? lastModified;

  String? get validator {
    final entityTag = etag;
    if (entityTag != null && entityTag.isNotEmpty) {
      return entityTag;
    }
    final modified = lastModified;
    if (modified != null && modified.isNotEmpty) {
      return modified;
    }
    return null;
  }

  bool matchesRelease(UpdateRelease release, String checksum) {
    return tag == release.tag &&
        version == release.version &&
        downloadUrl == release.downloadUrl.toString() &&
        (release.assetSize == null || expectedSize == release.assetSize) &&
        sha256.toLowerCase() == checksum.toLowerCase();
  }

  Map<String, dynamic> toJson() {
    return {
      'tag': tag,
      'version': version,
      'downloadUrl': downloadUrl,
      'expectedSize': expectedSize,
      'totalBytes': totalBytes,
      'sha256': sha256,
      'etag': etag,
      'lastModified': lastModified,
    };
  }
}

abstract class AppUpdateService {
  Future<String> currentVersion();

  Future<UpdateCheckResult> checkForUpdate();

  Future<UpdateRestoreResult> restoreUpdate(UpdateRelease release);

  Future<PreparedUpdate> downloadUpdate(
    UpdateRelease release, {
    required ValueChanged<UpdateDownloadProgress> onProgress,
  });

  Future<UpdateInstallOutcome> installUpdate(PreparedUpdate update);

  Future<void> restartApplication();

  void dispose();
}

class GitHubUpdateService implements AppUpdateService {
  GitHubUpdateService({
    http.Client? client,
    this.repository = 'FlicHane/note-and-note',
    bool? androidOverride,
    Directory? androidSupportDirectory,
  }) : _clientOverride = client,
       _androidOverride = androidOverride,
       _androidSupportDirectory = androidSupportDirectory;

  final String repository;
  final http.Client? _clientOverride;
  final bool? _androidOverride;
  final Directory? _androidSupportDirectory;
  Future<http.Client>? _clientFuture;
  Future<PreparedUpdate>? _activeDownload;
  String? _activeDownloadKey;
  UpdateDownloadProgress? _activeDownloadProgress;
  ValueChanged<UpdateDownloadProgress>? _activeDownloadListener;

  bool get _isAndroid => _androidOverride ?? Platform.isAndroid;

  Future<http.Client> get _client {
    return _clientFuture ??= _createClient();
  }

  Future<http.Client> _createClient() async {
    final override = _clientOverride;
    if (override != null) {
      return override;
    }
    if (Platform.isAndroid) {
      Map<String, dynamic>? proxy;
      try {
        proxy = await _updateChannel.invokeMapMethod<String, dynamic>(
          'httpProxy',
        );
      } on PlatformException {
        proxy = null;
      } on MissingPluginException {
        proxy = null;
      }
      final host = proxy?['host'];
      final port = proxy?['port'];
      if (host is String && host.isNotEmpty && port is int && port > 0) {
        final formattedHost = host.contains(':') && !host.startsWith('[')
            ? '[$host]'
            : host;
        final inner = HttpClient()
          ..connectionTimeout = const Duration(seconds: 20)
          ..findProxy = (uri) {
            if (uri.scheme == 'http' || uri.scheme == 'https') {
              return 'PROXY $formattedHost:$port';
            }
            return 'DIRECT';
          };
        return IOClient(inner);
      }
    }
    return http.Client();
  }

  static const _apiHeaders = {
    HttpHeaders.acceptHeader: 'application/vnd.github+json',
    HttpHeaders.userAgentHeader: 'Note-and-Note-Updater',
  };

  static const _downloadHeaders = {
    HttpHeaders.acceptHeader: '*/*',
    HttpHeaders.acceptEncodingHeader: 'identity',
    HttpHeaders.userAgentHeader: 'Note-and-Note-Updater',
  };

  @override
  Future<String> currentVersion() async {
    return appVersion;
  }

  @override
  Future<UpdateCheckResult> checkForUpdate() async {
    final current = await currentVersion();
    final response = await _get(
      Uri.https('api.github.com', '/repos/$repository/releases/latest'),
      headers: _apiHeaders,
    );
    if (response.statusCode == HttpStatus.notFound) {
      throw const UpdateException('GitHub 上还没有可用的正式版本');
    }
    if (response.statusCode != HttpStatus.ok) {
      throw UpdateException('检查更新失败：GitHub 返回 ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateException('检查更新失败：GitHub 返回的数据格式不正确');
    }

    final tag = (decoded['tag_name'] as String? ?? '').trim();
    final latest = _parseVersion(tag);
    await _cleanupInstalledUpdates(current);
    if (latest.compareTo(AppVersion.parse(current)) <= 0) {
      return UpdateCheckResult(currentVersion: current);
    }

    final assetName = _assetNameForPlatform();
    final assets = _readAssets(decoded);
    final asset = _findAsset(assets, assetName);
    if (asset == null) {
      throw UpdateException('最新版本缺少安装包：$assetName');
    }
    final downloadUrl = _isAndroid
        ? _proxiedDownloadUri(_requiredUri(asset, 'browser_download_url'))
        : _requiredUri(asset, 'browser_download_url');
    final checksumSha256 = _assetSha256(asset);
    final checksumAsset = _findAsset(assets, '$assetName.sha256');
    final checksumUrl = checksumAsset == null
        ? null
        : _isAndroid
        ? _proxiedDownloadUri(
            _requiredUri(checksumAsset, 'browser_download_url'),
          )
        : _requiredUri(checksumAsset, 'browser_download_url');
    if (checksumSha256 == null && checksumUrl == null) {
      throw UpdateException('最新版本缺少校验信息：$assetName.sha256');
    }
    final releaseUrl = Uri.tryParse(decoded['html_url'] as String? ?? '');
    final assetSize = asset['size'];
    return UpdateCheckResult(
      currentVersion: current,
      release: UpdateRelease(
        tag: tag,
        version: latest.toString(),
        title: (decoded['name'] as String? ?? tag).trim(),
        downloadUrl: downloadUrl,
        checksumUrl: checksumUrl,
        checksumSha256: checksumSha256,
        releaseUrl: releaseUrl ?? downloadUrl,
        assetSize: assetSize is int ? assetSize : null,
      ),
    );
  }

  @override
  Future<UpdateRestoreResult> restoreUpdate(UpdateRelease release) async {
    if (!_isAndroid) {
      return const UpdateRestoreResult();
    }
    if (_activeDownloadKey == _downloadKey(release)) {
      final progress = _activeDownloadProgress;
      if (progress != null) {
        return UpdateRestoreResult(progress: progress);
      }
    }
    final files = await _updateFiles(release);
    if (!await files.directory.exists()) {
      return const UpdateRestoreResult();
    }
    final hasArchive = await files.archive.exists();
    final hasPart = await files.part.exists();
    if (!hasArchive && !hasPart) {
      return const UpdateRestoreResult();
    }
    final record = await _readDownloadRecord(files.state);
    if (hasPart &&
        (record == null ||
            !record.matchesRelease(release, record.sha256) ||
            record.validator == null)) {
      await _deleteIfExists(files.part);
    }
    if (!await files.archive.exists() && !await files.part.exists()) {
      return const UpdateRestoreResult();
    }
    final expectedChecksum =
        release.checksumSha256 ??
        record?.sha256 ??
        await _resolveChecksum(release);
    return _restoreAndroidUpdate(release, files, expectedChecksum);
  }

  @override
  Future<PreparedUpdate> downloadUpdate(
    UpdateRelease release, {
    required ValueChanged<UpdateDownloadProgress> onProgress,
  }) {
    final key = _downloadKey(release);
    final active = _activeDownload;
    if (active != null && _activeDownloadKey == key) {
      _activeDownloadListener = onProgress;
      final progress = _activeDownloadProgress;
      if (progress != null) {
        onProgress(progress);
      }
      return active;
    }

    late final Future<PreparedUpdate> tracked;
    tracked =
        _downloadUpdate(
          release,
          onProgress: (progress) {
            _activeDownloadProgress = progress;
            _activeDownloadListener?.call(progress);
            onProgress(progress);
          },
        ).whenComplete(() {
          if (identical(_activeDownload, tracked)) {
            _activeDownload = null;
            _activeDownloadKey = null;
            _activeDownloadProgress = null;
            _activeDownloadListener = null;
          }
        });
    _activeDownload = tracked;
    _activeDownloadKey = key;
    _activeDownloadProgress = null;
    _activeDownloadListener = onProgress;
    return tracked;
  }

  Future<PreparedUpdate> _downloadUpdate(
    UpdateRelease release, {
    required ValueChanged<UpdateDownloadProgress> onProgress,
  }) async {
    if (!Platform.isWindows && !_isAndroid) {
      throw const UpdateException('当前平台暂不支持应用内更新');
    }

    final expectedChecksum = await _resolveChecksum(release);
    final files = await _updateFiles(release);
    if (_isAndroid) {
      await files.directory.create(recursive: true);
      final restored = await _restoreAndroidUpdate(
        release,
        files,
        expectedChecksum,
      );
      final prepared = restored.preparedUpdate;
      if (prepared != null) {
        final length = await files.archive.length();
        onProgress(
          UpdateDownloadProgress(
            received: length,
            total: release.assetSize ?? length,
          ),
        );
        return prepared;
      }
    } else {
      if (await files.directory.exists()) {
        await files.directory.delete(recursive: true);
      }
      await files.directory.create(recursive: true);
    }

    final fileName = _assetNameForPlatform();
    await _downloadToPart(
      release,
      files.part,
      files.state,
      expectedChecksum: expectedChecksum,
      onProgress: onProgress,
    );
    try {
      await _verifyChecksum(files.part, expectedChecksum);
    } on UpdateException {
      await _deleteIfExists(files.part);
      await _deleteIfExists(files.state);
      rethrow;
    }
    await _replaceFile(files.part, files.archive);
    final archiveLength = await files.archive.length();
    onProgress(
      UpdateDownloadProgress(
        received: archiveLength,
        total: release.assetSize ?? archiveLength,
      ),
    );

    if (_isAndroid) {
      return PreparedUpdate(
        release: release,
        payloadPath: files.archive.path,
        fileName: fileName,
      );
    }

    final stagingDirectory = Directory(
      p.join(files.directory.path, 'extracted'),
    );
    await stagingDirectory.create(recursive: true);
    final extraction = await Process.run(
      'powershell.exe',
      const [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        'Expand-Archive -LiteralPath \$env:NOTE_UPDATE_ARCHIVE '
            '-DestinationPath \$env:NOTE_UPDATE_STAGE -Force',
      ],
      environment: {
        'NOTE_UPDATE_ARCHIVE': files.archive.path,
        'NOTE_UPDATE_STAGE': stagingDirectory.path,
      },
      includeParentEnvironment: true,
    ).timeout(const Duration(seconds: 60));
    if (extraction.exitCode != 0) {
      throw UpdateException('解压更新包失败：${extraction.stderr}');
    }

    final bundleDirectory = _findWindowsBundle(stagingDirectory);
    if (bundleDirectory == null) {
      throw const UpdateException('更新包内容不完整，未找到 Windows 程序文件');
    }
    return PreparedUpdate(
      release: release,
      payloadPath: bundleDirectory.path,
      fileName: fileName,
    );
  }

  static String _downloadKey(UpdateRelease release) {
    return '${release.tag}|${release.downloadUrl}';
  }

  static Uri _proxiedDownloadUri(Uri uri) {
    if (uri.host != 'github.com' || uri.scheme != 'https') {
      return uri;
    }
    return Uri.parse('$_androidDownloadProxyPrefix$uri');
  }

  @override
  Future<UpdateInstallOutcome> installUpdate(PreparedUpdate update) async {
    if (_isAndroid) {
      final outcome = await _updateChannel.invokeMethod<String>('installApk', {
        'path': update.payloadPath,
      });
      return switch (outcome) {
        'installer_opened' => UpdateInstallOutcome.installerOpened,
        'permission_required' => UpdateInstallOutcome.permissionRequired,
        _ => throw const UpdateException('Android 安装器没有正常启动'),
      };
    }
    if (Platform.isWindows) {
      await _launchWindowsUpdater(update);
      return UpdateInstallOutcome.restarting;
    }
    throw const UpdateException('当前平台暂不支持应用内更新');
  }

  @override
  Future<void> restartApplication() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    exit(0);
  }

  @override
  void dispose() {
    final override = _clientOverride;
    if (override != null) {
      override.close();
      return;
    }
    final future = _clientFuture;
    if (future != null) {
      unawaited(future.then((client) => client.close()));
    }
  }

  Future<http.Response> _get(Uri uri, {Map<String, String>? headers}) async {
    try {
      final client = await _client;
      return await client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const UpdateException('连接 GitHub 超时，请稍后重试');
    } on SocketException {
      throw const UpdateException('无法连接 GitHub，请检查网络');
    } on http.ClientException catch (error) {
      throw UpdateException('无法连接 GitHub：${error.message}');
    }
  }

  Future<({Directory directory, File archive, File part, File state})>
  _updateFiles(UpdateRelease release) async {
    final isAndroid = _isAndroid;
    final root = isAndroid
        ? (_androidSupportDirectory ?? await getApplicationSupportDirectory())
        : await getTemporaryDirectory();
    final directory = Directory(
      p.join(
        root.path,
        isAndroid ? _androidUpdatesDirectoryName : _windowsUpdatesDirectoryName,
        _safePathPart(release.tag),
      ),
    );
    final archive = File(p.join(directory.path, _assetNameForPlatform()));
    return (
      directory: directory,
      archive: archive,
      part: File('${archive.path}.part'),
      state: File(p.join(directory.path, _downloadStateFileName)),
    );
  }

  Future<UpdateRestoreResult> _restoreAndroidUpdate(
    UpdateRelease release,
    ({Directory directory, File archive, File part, File state}) files,
    String expectedChecksum,
  ) async {
    final record = await _readDownloadRecord(files.state);
    if (await files.archive.exists()) {
      final length = await files.archive.length();
      final sizeMatches =
          release.assetSize == null || length == release.assetSize;
      if (sizeMatches) {
        try {
          await _verifyChecksum(files.archive, expectedChecksum);
          return UpdateRestoreResult(
            preparedUpdate: PreparedUpdate(
              release: release,
              payloadPath: files.archive.path,
              fileName: p.basename(files.archive.path),
            ),
            progress: UpdateDownloadProgress(
              received: length,
              total: release.assetSize ?? length,
            ),
          );
        } on UpdateException {
          await _deleteIfExists(files.archive);
        }
      } else {
        await _deleteIfExists(files.archive);
      }
    }
    if (!await files.part.exists()) {
      return const UpdateRestoreResult();
    }
    if (record == null ||
        !record.matchesRelease(release, expectedChecksum) ||
        record.validator == null) {
      await _deleteIfExists(files.part);
      return const UpdateRestoreResult();
    }
    final length = await files.part.length();
    final total = release.assetSize ?? record.totalBytes;
    if (total != null && length > total) {
      await _deleteIfExists(files.part);
      await _deleteIfExists(files.state);
      return const UpdateRestoreResult();
    }
    if (total != null && length == total) {
      try {
        await _verifyChecksum(files.part, expectedChecksum);
        await _replaceFile(files.part, files.archive);
        return UpdateRestoreResult(
          preparedUpdate: PreparedUpdate(
            release: release,
            payloadPath: files.archive.path,
            fileName: p.basename(files.archive.path),
          ),
          progress: UpdateDownloadProgress(received: length, total: total),
        );
      } on UpdateException {
        await _deleteIfExists(files.part);
        await _deleteIfExists(files.state);
        return const UpdateRestoreResult();
      }
    }
    if (length == 0) {
      await _deleteIfExists(files.part);
      return const UpdateRestoreResult();
    }
    return UpdateRestoreResult(
      progress: UpdateDownloadProgress(received: length, total: total),
    );
  }

  Future<void> _downloadToPart(
    UpdateRelease release,
    File part,
    File stateFile, {
    required String expectedChecksum,
    required ValueChanged<UpdateDownloadProgress> onProgress,
    bool allowResume = true,
  }) async {
    var record = await _readDownloadRecord(stateFile);
    var offset = 0;
    if (allowResume &&
        await part.exists() &&
        record != null &&
        record.matchesRelease(release, expectedChecksum) &&
        record.validator != null) {
      offset = await part.length();
      final total = release.assetSize ?? record.totalBytes;
      if (offset > 0 && (total == null || offset <= total)) {
        onProgress(UpdateDownloadProgress(received: offset, total: total));
        if (total != null && offset == total) {
          return;
        }
      } else {
        await _deleteIfExists(part);
        await _deleteIfExists(stateFile);
        record = null;
        offset = 0;
      }
    } else {
      await _deleteIfExists(part);
      await _deleteIfExists(stateFile);
      record = null;
    }

    final request = http.Request('GET', release.downloadUrl)
      ..headers.addAll(_downloadHeaders);
    if (offset > 0) {
      request.headers[HttpHeaders.rangeHeader] = 'bytes=$offset-';
      request.headers['if-range'] = record!.validator!;
    }
    final client = await _client;
    final http.StreamedResponse response;
    try {
      response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const UpdateException('连接下载地址超时，请稍后重试');
    } on SocketException {
      throw const UpdateException('无法连接下载地址，请检查网络');
    } on http.ClientException catch (error) {
      throw UpdateException('无法连接下载地址：${error.message}');
    }

    int? total;
    var writeOffset = offset;
    if (response.statusCode == HttpStatus.partialContent) {
      final range = _parseContentRange(
        response.headers[HttpHeaders.contentRangeHeader],
      );
      total = release.assetSize ?? range?.total ?? record?.totalBytes;
      final rangeMatches =
          range != null &&
          range.start == offset &&
          (release.assetSize == null || range.total == release.assetSize);
      if (offset == 0 || !rangeMatches) {
        await _cancelResponse(response);
        await _deleteIfExists(part);
        await _deleteIfExists(stateFile);
        if (!allowResume) {
          throw const UpdateException('下载服务器返回了错误的续传范围');
        }
        return _downloadToPart(
          release,
          part,
          stateFile,
          expectedChecksum: expectedChecksum,
          onProgress: onProgress,
          allowResume: false,
        );
      }
      record = _newDownloadRecord(
        release,
        expectedChecksum,
        response.headers,
        total,
        fallback: record,
      );
      await _writeDownloadRecord(stateFile, record);
      onProgress(UpdateDownloadProgress(received: offset, total: total));
    } else if (response.statusCode == HttpStatus.ok) {
      total = response.contentLength ?? release.assetSize;
      if (offset > 0) {
        await _deleteIfExists(part);
        await _deleteIfExists(stateFile);
      }
      record = _newDownloadRecord(
        release,
        expectedChecksum,
        response.headers,
        total,
      );
      await _writeDownloadRecord(stateFile, record);
      writeOffset = 0;
      onProgress(UpdateDownloadProgress(received: 0, total: total));
    } else if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
      await _cancelResponse(response);
      final knownTotal = release.assetSize ?? record?.totalBytes;
      if (offset > 0 && knownTotal != null && offset == knownTotal) {
        onProgress(UpdateDownloadProgress(received: offset, total: knownTotal));
        return;
      }
      await _deleteIfExists(part);
      await _deleteIfExists(stateFile);
      if (!allowResume) {
        throw const UpdateException('下载续传失败，请重试');
      }
      return _downloadToPart(
        release,
        part,
        stateFile,
        expectedChecksum: expectedChecksum,
        onProgress: onProgress,
        allowResume: false,
      );
    } else {
      await _cancelResponse(response);
      throw UpdateException('下载安装包失败：GitHub 返回 ${response.statusCode}');
    }

    final sink = part.openWrite(
      mode: writeOffset > 0 ? FileMode.append : FileMode.write,
    );
    var received = writeOffset;
    var lastPercent = -1;
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        sink.add(chunk);
        received += chunk.length;
        final bytes = total;
        if (bytes != null && bytes > 0) {
          final percent = (received * 100 / bytes).floor().clamp(0, 100);
          if (percent != lastPercent) {
            lastPercent = percent;
            onProgress(
              UpdateDownloadProgress(received: received, total: bytes),
            );
          }
        }
      }
      await sink.flush();
    } on TimeoutException {
      throw const UpdateException('下载安装包超时，请检查网络后重试');
    } on SocketException {
      throw const UpdateException('下载安装包中断，请检查网络后重试');
    } on http.ClientException catch (error) {
      throw UpdateException('下载安装包中断：${error.message}');
    } finally {
      await sink.close();
    }
    if (total != null && received != total) {
      throw UpdateException('安装包下载不完整：$received/$total 字节');
    }
    onProgress(UpdateDownloadProgress(received: received, total: total));
  }

  Future<void> _cancelResponse(http.StreamedResponse response) async {
    await response.stream.listen((_) {}).cancel();
  }

  _DownloadRecord _newDownloadRecord(
    UpdateRelease release,
    String expectedChecksum,
    Map<String, String> headers,
    int? total, {
    _DownloadRecord? fallback,
  }) {
    return _DownloadRecord(
      tag: release.tag,
      version: release.version,
      downloadUrl: release.downloadUrl.toString(),
      expectedSize: release.assetSize,
      totalBytes: total ?? fallback?.totalBytes,
      sha256: expectedChecksum.toLowerCase(),
      etag: headers['etag'] ?? fallback?.etag,
      lastModified: headers['last-modified'] ?? fallback?.lastModified,
    );
  }

  Future<_DownloadRecord?> _readDownloadRecord(File file) async {
    try {
      if (!await file.exists()) {
        return null;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return _DownloadRecord.fromJson(decoded);
    } on Object {
      return null;
    }
  }

  Future<void> _writeDownloadRecord(File file, _DownloadRecord record) async {
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(record.toJson()), flush: true);
    try {
      await temporary.rename(file.path);
    } on FileSystemException {
      await _deleteIfExists(file);
      await temporary.rename(file.path);
    }
  }

  ({int start, int end, int? total})? _parseContentRange(String? header) {
    if (header == null) {
      return null;
    }
    final match = RegExp(
      r'^bytes (\d+)-(\d+)/(\d+|\*)$',
    ).firstMatch(header.trim());
    if (match == null) {
      return null;
    }
    return (
      start: int.parse(match.group(1)!),
      end: int.parse(match.group(2)!),
      total: match.group(3) == '*' ? null : int.parse(match.group(3)!),
    );
  }

  Future<void> _replaceFile(File source, File destination) async {
    await _deleteIfExists(destination);
    await source.rename(destination.path);
  }

  Future<void> _cleanupInstalledUpdates(String currentVersion) async {
    if (!_isAndroid) {
      return;
    }
    try {
      final supportDirectory =
          _androidSupportDirectory ?? await getApplicationSupportDirectory();
      final updatesDirectory = Directory(
        p.join(supportDirectory.path, _androidUpdatesDirectoryName),
      );
      if (!await updatesDirectory.exists()) {
        return;
      }
      final current = AppVersion.parse(currentVersion);
      await for (final entity in updatesDirectory.list(followLinks: false)) {
        if (entity is! Directory) {
          continue;
        }
        final record = await _readDownloadRecord(
          File(p.join(entity.path, _downloadStateFileName)),
        );
        if (record == null) {
          continue;
        }
        final version = AppVersion.parse(record.version);
        if (version.compareTo(current) <= 0) {
          await entity.delete(recursive: true);
        }
      }
    } on Object {
      return;
    }
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      return;
    }
  }

  Future<String> _resolveChecksum(UpdateRelease release) async {
    final digest = release.checksumSha256;
    if (digest != null) {
      return digest;
    }
    final checksumUrl = release.checksumUrl;
    if (checksumUrl == null) {
      throw const UpdateException('缺少安装包校验信息');
    }
    final response = await _get(checksumUrl, headers: _apiHeaders);
    if (response.statusCode != HttpStatus.ok) {
      throw UpdateException('下载校验文件失败：GitHub 返回 ${response.statusCode}');
    }
    final match = RegExp(
      r'[A-Fa-f0-9]{64}',
    ).firstMatch(utf8.decode(response.bodyBytes));
    if (match == null) {
      throw const UpdateException('校验文件格式不正确');
    }
    return match.group(0)!.toLowerCase();
  }

  Future<void> _verifyChecksum(File file, String expectedSha256) async {
    final actual = await sha256.bind(file.openRead()).first;
    if (actual.toString().toLowerCase() != expectedSha256.toLowerCase()) {
      throw const UpdateException('安装包校验失败，文件可能已损坏');
    }
  }

  Future<void> _launchWindowsUpdater(PreparedUpdate update) async {
    final executable = File(Platform.resolvedExecutable);
    final targetDirectory = executable.parent;
    final updaterDirectory = await Directory.systemTemp.createTemp(
      'note_and_note_updater_',
    );
    final backupDirectory = Directory(
      p.join(
        updaterDirectory.path,
        'backup_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await startWindowsUpdaterScript(
      parentPid: pid,
      sourceDir: update.payloadPath,
      targetDir: targetDirectory.path,
      executable: p.basename(executable.path),
      backupDir: backupDirectory.path,
      logPath: p.join(updaterDirectory.path, 'update.log'),
      scriptDirectory: updaterDirectory.path,
    );
  }

  static AppVersion _parseVersion(String raw) {
    try {
      return AppVersion.parse(raw);
    } on FormatException {
      throw UpdateException('最新版本号无法识别：$raw');
    }
  }

  static List<Map<String, dynamic>> _readAssets(Map<String, dynamic> release) {
    final result = <Map<String, dynamic>>[];
    final assets = release['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map<String, dynamic>) {
          result.add(asset);
        }
      }
    }
    return result;
  }

  static String? _assetSha256(Map<String, dynamic> asset) {
    final digest = asset['digest'];
    if (digest is! String) {
      return null;
    }
    final match = RegExp(
      r'^sha256:([A-Fa-f0-9]{64})$',
    ).firstMatch(digest.trim());
    return match?.group(1)?.toLowerCase();
  }

  static Map<String, dynamic>? _findAsset(
    List<Map<String, dynamic>> assets,
    String name,
  ) {
    for (final asset in assets) {
      if (asset['name'] == name) {
        return asset;
      }
    }
    return null;
  }

  static Uri _requiredUri(Map<String, dynamic> asset, String field) {
    final value = asset[field];
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null) {
      throw const UpdateException('GitHub 返回的安装包下载地址无效');
    }
    return uri;
  }

  String _assetNameForPlatform() {
    if (_isAndroid) {
      return _androidAssetName;
    }
    if (Platform.isWindows) {
      return _windowsAssetName;
    }
    throw const UpdateException('当前平台暂不支持应用内更新');
  }

  static String _safePathPart(String value) {
    return value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  static Directory? _findWindowsBundle(Directory stagingDirectory) {
    final candidates = <Directory>[
      stagingDirectory,
      ...stagingDirectory.listSync(followLinks: false).whereType<Directory>(),
    ];
    for (final directory in candidates) {
      final executable = File(p.join(directory.path, 'note_and_note.exe'));
      final runtime = File(p.join(directory.path, 'flutter_windows.dll'));
      final data = Directory(p.join(directory.path, 'data'));
      if (executable.existsSync() &&
          runtime.existsSync() &&
          data.existsSync()) {
        return directory;
      }
    }
    return null;
  }
}

/// 把更新脚本写入 [scriptDirectory]，再启动一个 PowerShell 进程执行它。
///
/// 脚本会等进程 [parentPid] 退出后，用 [sourceDir] 覆盖 [targetDir]，
/// 并重新启动其中的 [executable]。
@visibleForTesting
Future<void> startWindowsUpdaterScript({
  required int parentPid,
  required String sourceDir,
  required String targetDir,
  required String executable,
  required String backupDir,
  required String logPath,
  required String scriptDirectory,
}) async {
  final script = File(p.join(scriptDirectory, 'update.ps1'));
  await script.writeAsString(_windowsUpdaterScript, flush: true);

  final powershell = p.join(
    Platform.environment['SystemRoot'] ?? r'C:\Windows',
    'System32',
    'WindowsPowerShell',
    'v1.0',
    'powershell.exe',
  );
  // Do not start PowerShell detached: on Windows it exits immediately
  // without running the script. A regular child process keeps running
  // after this application exits.
  await Process.start(powershell, [
    '-NoProfile',
    '-NonInteractive',
    '-ExecutionPolicy',
    'Bypass',
    '-WindowStyle',
    'Hidden',
    '-File',
    script.path,
    '-ParentPid',
    parentPid.toString(),
    '-SourceDir',
    sourceDir,
    '-TargetDir',
    targetDir,
    '-Executable',
    executable,
    '-BackupDir',
    backupDir,
    '-LogPath',
    logPath,
  ], workingDirectory: scriptDirectory);
}

const _windowsUpdaterScript = r'''
param(
  [int]$ParentPid,
  [string]$SourceDir,
  [string]$TargetDir,
  [string]$Executable,
  [string]$BackupDir,
  [string]$LogPath
)

$ErrorActionPreference = 'Stop'

function Write-UpdateLog([string]$Message) {
  Add-Content -LiteralPath $LogPath -Value ((Get-Date -Format o) + ' ' + $Message)
}

try {
  $deadline = (Get-Date).AddSeconds(30)
  while (Get-Process -Id $ParentPid -ErrorAction SilentlyContinue) {
    if ((Get-Date) -gt $deadline) {
      throw 'Timed out waiting for the app to exit.'
    }
    Start-Sleep -Milliseconds 200
  }

  New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
  New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
  Copy-Item -Path (Join-Path $TargetDir '*') -Destination $BackupDir -Recurse -Force

  $copied = $false
  for ($attempt = 0; $attempt -lt 30; $attempt++) {
    try {
      Copy-Item -Path (Join-Path $SourceDir '*') -Destination $TargetDir -Recurse -Force
      $copied = $true
      break
    } catch {
      if ($attempt -eq 29) {
        throw
      }
      Start-Sleep -Milliseconds 300
    }
  }
  if (-not $copied) {
    throw 'Failed to copy update files.'
  }

  Start-Process -FilePath (Join-Path $TargetDir $Executable) -WorkingDirectory $TargetDir
  Write-UpdateLog 'Update installed.'
  Remove-Item -LiteralPath $BackupDir -Recurse -Force -ErrorAction SilentlyContinue
} catch {
  Write-UpdateLog ('Update failed: ' + $_.Exception.Message)
  try {
    $backupItems = @(Get-ChildItem -LiteralPath $BackupDir -ErrorAction SilentlyContinue)
    if ($backupItems.Count -gt 0) {
      Copy-Item -Path (Join-Path $BackupDir '*') -Destination $TargetDir -Recurse -Force
    }
    $targetExecutable = Join-Path $TargetDir $Executable
    if (Test-Path -LiteralPath $targetExecutable) {
      Start-Process -FilePath $targetExecutable -WorkingDirectory $TargetDir
    }
  } catch {
    Write-UpdateLog ('Rollback failed: ' + $_.Exception.Message)
  }
}
''';
