import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_version.dart';

const _updateChannel = MethodChannel('note_and_note/update');
const _windowsAssetName = 'Note-and-Note-Windows.zip';
const _androidAssetName = 'Note-and-Note-Android.apk';
const _parallelDownloadThreshold = 2 * 1024 * 1024;
const _parallelDownloadWorkers = 16;
const _parallelChunkTargetBytes = 1024 * 1024;
const _parallelMinChunks = 8;
const _parallelMaxChunks = 48;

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

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AppUpdateService {
  Future<String> currentVersion();

  Future<UpdateCheckResult> checkForUpdate();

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
  }) : _clientOverride = client;

  final String repository;
  final http.Client? _clientOverride;
  Future<http.Client>? _clientFuture;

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
    if (latest.compareTo(AppVersion.parse(current)) <= 0) {
      return UpdateCheckResult(currentVersion: current);
    }

    final assetName = _assetNameForPlatform();
    final assets = _readAssets(decoded);
    final asset = _findAsset(assets, assetName);
    if (asset == null) {
      throw UpdateException('最新版本缺少安装包：$assetName');
    }
    final downloadUrl = _requiredUri(asset, 'browser_download_url');
    final checksumSha256 = _assetSha256(asset);
    final checksumAsset = _findAsset(assets, '$assetName.sha256');
    final checksumUrl = checksumAsset == null
        ? null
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
  Future<PreparedUpdate> downloadUpdate(
    UpdateRelease release, {
    required ValueChanged<UpdateDownloadProgress> onProgress,
  }) async {
    if (!Platform.isWindows && !Platform.isAndroid) {
      throw const UpdateException('当前平台暂不支持应用内更新');
    }

    final expectedChecksum = await _resolveChecksum(release);
    final temporaryDirectory = await getTemporaryDirectory();
    final updateDirectory = Directory(
      p.join(
        temporaryDirectory.path,
        'note_and_note_updates',
        _safePathPart(release.tag),
      ),
    );
    if (await updateDirectory.exists()) {
      await updateDirectory.delete(recursive: true);
    }
    await updateDirectory.create(recursive: true);

    final fileName = _assetNameForPlatform();
    final archive = File(p.join(updateDirectory.path, fileName));
    await _downloadFile(
      release.downloadUrl,
      archive,
      expectedSize: release.assetSize,
      onProgress: onProgress,
    );
    await _verifyChecksum(archive, expectedChecksum);

    if (Platform.isAndroid) {
      return PreparedUpdate(
        release: release,
        payloadPath: archive.path,
        fileName: fileName,
      );
    }

    final stagingDirectory = Directory(
      p.join(updateDirectory.path, 'extracted'),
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
        'NOTE_UPDATE_ARCHIVE': archive.path,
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

  @override
  Future<UpdateInstallOutcome> installUpdate(PreparedUpdate update) async {
    if (Platform.isWindows) {
      await _launchWindowsUpdater(update);
      return UpdateInstallOutcome.restarting;
    }
    if (Platform.isAndroid) {
      final outcome = await _updateChannel.invokeMethod<String>('installApk', {
        'path': update.payloadPath,
      });
      return switch (outcome) {
        'installer_opened' => UpdateInstallOutcome.installerOpened,
        'permission_required' => UpdateInstallOutcome.permissionRequired,
        _ => throw const UpdateException('Android 安装器没有正常启动'),
      };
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

  Future<void> _downloadFile(
    Uri uri,
    File destination, {
    required int? expectedSize,
    required ValueChanged<UpdateDownloadProgress> onProgress,
  }) async {
    if (expectedSize != null && expectedSize >= _parallelDownloadThreshold) {
      var supportsParallel = false;
      try {
        supportsParallel = await _supportsParallelDownload(uri, expectedSize);
      } on Exception {
        supportsParallel = false;
      }
      if (supportsParallel) {
        try {
          await _downloadParallel(
            uri,
            destination,
            total: expectedSize,
            onProgress: onProgress,
          );
          return;
        } on Exception {
          onProgress(UpdateDownloadProgress(received: 0, total: expectedSize));
        }
      }
    }
    await _downloadSingle(
      uri,
      destination,
      expectedSize: expectedSize,
      onProgress: onProgress,
    );
  }

  Future<void> _downloadSingle(
    Uri uri,
    File destination, {
    required int? expectedSize,
    required ValueChanged<UpdateDownloadProgress> onProgress,
  }) async {
    final request = http.Request('GET', uri)..headers.addAll(_downloadHeaders);
    final client = await _client;
    final http.StreamedResponse response;
    try {
      response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const UpdateException('连接下载地址超时，请稍后重试');
    }
    if (response.statusCode != HttpStatus.ok) {
      throw UpdateException('下载安装包失败：GitHub 返回 ${response.statusCode}');
    }

    final total = response.contentLength ?? expectedSize;
    final sink = destination.openWrite();
    var received = 0;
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
    } finally {
      await sink.close();
    }
    if (total != null && received != total) {
      throw UpdateException('安装包下载不完整：$received/$total 字节');
    }
    onProgress(UpdateDownloadProgress(received: received, total: total));
  }

  Future<bool> _supportsParallelDownload(Uri uri, int expectedSize) async {
    final request = http.Request('GET', uri)
      ..headers.addAll(_downloadHeaders)
      ..headers[HttpHeaders.rangeHeader] = 'bytes=0-0';
    final client = await _client;
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != HttpStatus.partialContent) {
      await response.stream.listen((_) {}).cancel();
      return false;
    }
    await response.stream.drain<void>();
    final contentRange = response.headers[HttpHeaders.contentRangeHeader] ?? '';
    final match = RegExp(r'^bytes 0-0/(\d+)$').firstMatch(contentRange.trim());
    if (match == null) {
      return false;
    }
    return int.tryParse(match.group(1)!) == expectedSize;
  }

  Future<void> _downloadParallel(
    Uri uri,
    File destination, {
    required int total,
    required ValueChanged<UpdateDownloadProgress> onProgress,
  }) async {
    final targetChunks = (total / _parallelChunkTargetBytes).ceil();
    final chunkCount = math.min(
      _parallelMaxChunks,
      math.max(_parallelMinChunks, targetChunks),
    );
    final chunkSize = (total / chunkCount).ceil();
    final ranges = <({int start, int end})>[];
    final parts = <File>[];
    for (var index = 0; index < chunkCount; index++) {
      final start = index * chunkSize;
      if (start >= total) {
        break;
      }
      final end = math.min(total - 1, start + chunkSize - 1);
      ranges.add((start: start, end: end));
      parts.add(File('${destination.path}.part$index'));
    }

    final receivedByChunk = List<int>.filled(ranges.length, 0);
    var received = 0;
    var lastPercent = -1;

    void reportProgress(int index, int length) {
      receivedByChunk[index] += length;
      received += length;
      final percent = (received * 100 / total).floor().clamp(0, 100);
      if (percent != lastPercent) {
        lastPercent = percent;
        onProgress(UpdateDownloadProgress(received: received, total: total));
      }
    }

    void resetChunkProgress(int index) {
      received -= receivedByChunk[index];
      receivedByChunk[index] = 0;
      final percent = (received * 100 / total).floor().clamp(0, 100);
      if (percent != lastPercent) {
        lastPercent = percent;
        onProgress(UpdateDownloadProgress(received: received, total: total));
      }
    }

    var nextChunk = 0;
    Future<void> runWorker() async {
      while (true) {
        final index = nextChunk;
        if (index >= ranges.length) {
          return;
        }
        nextChunk = index + 1;
        await _downloadRangeWithRetry(
          uri,
          parts[index],
          start: ranges[index].start,
          end: ranges[index].end,
          onChunk: (length) => reportProgress(index, length),
          onReset: () => resetChunkProgress(index),
        );
      }
    }

    try {
      for (final part in parts) {
        await _deleteIfExists(part);
      }
      final workerCount = math.min(_parallelDownloadWorkers, ranges.length);
      await Future.wait([for (var i = 0; i < workerCount; i++) runWorker()]);
      if (received != total) {
        throw UpdateException('分段下载数据不完整：$received/$total 字节');
      }

      final sink = destination.openWrite();
      try {
        for (final part in parts) {
          await sink.addStream(part.openRead());
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      onProgress(UpdateDownloadProgress(received: received, total: total));
    } finally {
      for (final part in parts) {
        await _deleteIfExists(part);
      }
    }
  }

  Future<void> _downloadRangeWithRetry(
    Uri uri,
    File destination, {
    required int start,
    required int end,
    required ValueChanged<int> onChunk,
    required VoidCallback onReset,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) {
        onReset();
      }
      try {
        await _downloadRange(
          uri,
          destination,
          start: start,
          end: end,
          onChunk: onChunk,
        );
        return;
      } on Exception catch (error) {
        lastError = error;
      }
    }
    if (lastError is UpdateException) {
      throw lastError;
    }
    throw UpdateException('下载安装包分段失败：$lastError');
  }

  Future<void> _downloadRange(
    Uri uri,
    File destination, {
    required int start,
    required int end,
    required ValueChanged<int> onChunk,
  }) async {
    final request = http.Request('GET', uri)
      ..headers.addAll(_downloadHeaders)
      ..headers[HttpHeaders.rangeHeader] = 'bytes=$start-$end';
    final client = await _client;
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != HttpStatus.partialContent) {
      await response.stream.listen((_) {}).cancel();
      throw UpdateException('下载服务器不支持分段下载：${response.statusCode}');
    }
    final contentRange = response.headers[HttpHeaders.contentRangeHeader] ?? '';
    final match = RegExp(
      r'^bytes (\d+)-(\d+)/(\d+)$',
    ).firstMatch(contentRange.trim());
    if (match == null ||
        int.tryParse(match.group(1)!) != start ||
        int.tryParse(match.group(2)!) != end) {
      await response.stream.listen((_) {}).cancel();
      throw const UpdateException('下载服务器返回了错误的分段范围');
    }

    final expectedLength = end - start + 1;
    final sink = destination.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        sink.add(chunk);
        received += chunk.length;
        onChunk(chunk.length);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (received != expectedLength) {
      throw UpdateException('安装包分段不完整：$received/$expectedLength 字节');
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
    final script = File(p.join(updaterDirectory.path, 'update.ps1'));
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
    await Process.start(
      powershell,
      [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        script.path,
        '-ParentPid',
        pid.toString(),
        '-SourceDir',
        update.payloadPath,
        '-TargetDir',
        targetDirectory.path,
        '-Executable',
        p.basename(executable.path),
        '-BackupDir',
        backupDirectory.path,
        '-LogPath',
        p.join(updaterDirectory.path, 'update.log'),
      ],
      workingDirectory: updaterDirectory.path,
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

  static String _assetNameForPlatform() {
    if (Platform.isWindows) {
      return _windowsAssetName;
    }
    if (Platform.isAndroid) {
      return _androidAssetName;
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
