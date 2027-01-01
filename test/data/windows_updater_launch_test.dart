import 'dart:io';

import 'package:flics_thing/data/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  test(
    'Windows 更新脚本经生产启动路径运行，替换旧文件并启动新程序',
    () async {
      final sandbox = await Directory.systemTemp.createTemp(
        'note_and_note_updater_test_',
      );
      addTearDown(() async {
        try {
          await sandbox.delete(recursive: true);
        } on FileSystemException {
          return;
        }
      });

      final targetDir = Directory(p.join(sandbox.path, 'target dir'));
      final sourceDir = Directory(p.join(sandbox.path, 'source dir'));
      final updaterDir = Directory(p.join(sandbox.path, 'updater'));
      await targetDir.create(recursive: true);
      await sourceDir.create(recursive: true);
      await updaterDir.create(recursive: true);

      await File(p.join(targetDir.path, 'old.txt')).writeAsString('old');
      await File(p.join(sourceDir.path, 'version.txt')).writeAsString('1.0.7');
      await File(
        p.join(sourceDir.path, 'note_and_note.cmd'),
      ).writeAsString('@echo launched> "%~dp0launched.txt"\r\n');

      final finished = await Process.start('cmd.exe', ['/c', 'exit']);
      final parentPid = finished.pid;
      await finished.exitCode;

      await startWindowsUpdaterScript(
        parentPid: parentPid,
        sourceDir: sourceDir.path,
        targetDir: targetDir.path,
        executable: 'note_and_note.cmd',
        backupDir: p.join(updaterDir.path, 'backup'),
        logPath: p.join(updaterDir.path, 'update.log'),
        scriptDirectory: updaterDir.path,
      );

      final logFile = File(p.join(updaterDir.path, 'update.log'));
      final launchedFile = File(p.join(targetDir.path, 'launched.txt'));
      await _waitUntil(() => logFile.existsSync() && launchedFile.existsSync());

      expect(logFile.existsSync(), isTrue, reason: '更新脚本没有执行');
      expect(logFile.readAsStringSync(), contains('Update installed.'));
      expect(
        File(p.join(targetDir.path, 'version.txt')).readAsStringSync(),
        '1.0.7',
      );
      expect(launchedFile.existsSync(), isTrue, reason: '更新后的程序没有被启动');
    },
    skip: Platform.isWindows ? false : '仅 Windows 提供 PowerShell 更新脚本',
  );
}
