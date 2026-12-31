import 'package:flutter/cupertino.dart';

import '../data/update_service.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_dialog.dart';
import 'fluent/fluent_tokens.dart';

class AppUpdateSection extends StatefulWidget {
  const AppUpdateSection({super.key, required this.service});

  final AppUpdateService service;

  @override
  State<AppUpdateSection> createState() => _AppUpdateSectionState();
}

class _AppUpdateSectionState extends State<AppUpdateSection> {
  late Future<String> _version;

  @override
  void initState() {
    super.initState();
    _version = widget.service.currentVersion();
  }

  Future<void> _openUpdateDialog() async {
    await showCupertinoDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(service: widget.service),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '应用更新',
          style: FluentType.subheading.copyWith(
            color: FluentColors.textPrimary,
          ),
        ),
        const SizedBox(height: FluentSpacing.sm),
        FutureBuilder<String>(
          future: _version,
          builder: (context, snapshot) {
            final version = snapshot.data;
            return Text(
              version == null ? '正在读取当前版本…' : '当前版本 $version',
              style: FluentType.body.copyWith(
                color: FluentColors.textSecondary,
              ),
            );
          },
        ),
        const SizedBox(height: FluentSpacing.md),
        FluentButton(
          key: const ValueKey('settings-check-update'),
          variant: FluentButtonVariant.standard,
          expand: true,
          onPressed: _openUpdateDialog,
          child: const Text('检查更新'),
        ),
      ],
    );
  }
}

enum _UpdatePhase {
  checking,
  upToDate,
  available,
  downloading,
  preparing,
  restarting,
  installerOpened,
  permissionRequired,
  error,
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.service});

  final AppUpdateService service;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  _UpdatePhase _phase = _UpdatePhase.checking;
  UpdateCheckResult? _checkResult;
  PreparedUpdate? _preparedUpdate;
  double? _downloadProgress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _phase = _UpdatePhase.checking;
      _checkResult = null;
      _preparedUpdate = null;
      _downloadProgress = null;
      _error = null;
    });
    try {
      final result = await widget.service.checkForUpdate();
      if (!mounted) {
        return;
      }
      setState(() {
        _checkResult = result;
        _phase = result.hasUpdate
            ? _UpdatePhase.available
            : _UpdatePhase.upToDate;
      });
    } on Object catch (error) {
      _showError(error);
    }
  }

  Future<void> _startUpdate() async {
    final preparedUpdate = _preparedUpdate;
    if (preparedUpdate != null) {
      await _installPrepared(preparedUpdate);
      return;
    }
    final release = _checkResult?.release;
    if (release == null) {
      return;
    }
    setState(() {
      _phase = _UpdatePhase.downloading;
      _downloadProgress = null;
      _error = null;
    });
    try {
      final prepared = await widget.service.downloadUpdate(
        release,
        onProgress: (progress) {
          if (!mounted) {
            return;
          }
          setState(() => _downloadProgress = progress.fraction);
        },
      );
      if (!mounted) {
        return;
      }
      _preparedUpdate = prepared;
      await _installPrepared(prepared);
    } on Object catch (error) {
      _showError(error);
    }
  }

  Future<void> _installPrepared(PreparedUpdate prepared) async {
    if (!mounted) {
      return;
    }
    setState(() => _phase = _UpdatePhase.preparing);
    try {
      final outcome = await widget.service.installUpdate(prepared);
      if (!mounted) {
        return;
      }
      switch (outcome) {
        case UpdateInstallOutcome.restarting:
          setState(() => _phase = _UpdatePhase.restarting);
          await widget.service.restartApplication();
        case UpdateInstallOutcome.installerOpened:
          setState(() => _phase = _UpdatePhase.installerOpened);
        case UpdateInstallOutcome.permissionRequired:
          setState(() => _phase = _UpdatePhase.permissionRequired);
      }
    } on Object catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = _UpdatePhase.error;
      _error = error is UpdateException ? error.message : error.toString();
    });
  }

  void _close() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return FluentDialog(
      title: '应用更新',
      content: _buildContent(),
      actions: _buildActions(),
    );
  }

  Widget _buildContent() {
    final release = _checkResult?.release;
    final currentVersion = _checkResult?.currentVersion;
    return switch (_phase) {
      _UpdatePhase.checking => const _BusyMessage(text: '正在检查更新…'),
      _UpdatePhase.upToDate => Text('当前已是最新版本（$currentVersion）。'),
      _UpdatePhase.available => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('发现新版本 ${release?.version ?? ''}，当前版本 $currentVersion。'),
          const SizedBox(height: FluentSpacing.sm),
          const Text('更新会下载并校验安装包，然后自动完成安装。'),
        ],
      ),
      _UpdatePhase.downloading => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UpdateProgressBar(value: _downloadProgress),
          const SizedBox(height: FluentSpacing.md),
          Text(
            _downloadProgress == null
                ? '正在下载安装包…'
                : '正在下载 ${(_downloadProgress! * 100).round()}%',
          ),
        ],
      ),
      _UpdatePhase.preparing => const _BusyMessage(text: '正在准备更新…'),
      _UpdatePhase.restarting => const _BusyMessage(text: '正在重启并完成更新…'),
      _UpdatePhase.installerOpened => const Text('已打开系统安装界面，请按提示确认安装。'),
      _UpdatePhase.permissionRequired => const Text(
        '请先允许 Note and Note 安装未知应用，返回后点击“继续安装”。',
      ),
      _UpdatePhase.error => Text(
        '更新失败：$_error',
        key: const ValueKey('settings-update-error'),
        style: const TextStyle(color: FluentColors.error),
      ),
    };
  }

  List<Widget> _buildActions() {
    return switch (_phase) {
      _UpdatePhase.checking => [
        FluentButton(
          variant: FluentButtonVariant.subtle,
          onPressed: _close,
          child: const Text('取消'),
        ),
      ],
      _UpdatePhase.available => [
        FluentButton(
          variant: FluentButtonVariant.subtle,
          onPressed: _close,
          child: const Text('稍后'),
        ),
        FluentButton(
          key: const ValueKey('settings-one-click-update'),
          variant: FluentButtonVariant.primary,
          onPressed: _startUpdate,
          child: const Text('一键更新'),
        ),
      ],
      _UpdatePhase.permissionRequired => [
        FluentButton(
          variant: FluentButtonVariant.subtle,
          onPressed: _close,
          child: const Text('关闭'),
        ),
        FluentButton(
          variant: FluentButtonVariant.primary,
          onPressed: _startUpdate,
          child: const Text('继续安装'),
        ),
      ],
      _UpdatePhase.error => [
        FluentButton(
          variant: FluentButtonVariant.subtle,
          onPressed: _close,
          child: const Text('关闭'),
        ),
        FluentButton(
          variant: FluentButtonVariant.primary,
          onPressed: _check,
          child: const Text('重试'),
        ),
      ],
      _UpdatePhase.upToDate || _UpdatePhase.installerOpened => [
        FluentButton(
          variant: FluentButtonVariant.primary,
          onPressed: _close,
          child: const Text('关闭'),
        ),
      ],
      _UpdatePhase.downloading ||
      _UpdatePhase.preparing ||
      _UpdatePhase.restarting => const [],
    };
  }
}

class _BusyMessage extends StatelessWidget {
  const _BusyMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const CupertinoActivityIndicator(
          radius: 8,
          color: FluentColors.primary,
        ),
        const SizedBox(width: FluentSpacing.md),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _UpdateProgressBar extends StatelessWidget {
  const _UpdateProgressBar({this.value});

  final double? value;

  @override
  Widget build(BuildContext context) {
    final progress = (value ?? 0).clamp(0, 1).toDouble();
    return SizedBox(
      height: 6,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(FluentRadius.pill),
        child: ColoredBox(
          color: FluentColors.divider,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Align(
                alignment: Alignment.centerLeft,
                child: AnimatedContainer(
                  duration: value == null
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  curve: Curves.easeOut,
                  width: constraints.maxWidth * progress,
                  color: FluentColors.primary,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
