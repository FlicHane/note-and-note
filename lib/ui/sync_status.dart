import 'package:flutter/cupertino.dart';

import '../state/sync_controller.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_tokens.dart';

class SyncStatus extends StatelessWidget {
  const SyncStatus({super.key, required this.controller, this.expand = false});

  final SyncController controller;
  final bool expand;

  String _label() {
    switch (controller.phase) {
      case SyncPhase.unconfigured:
        return controller.message ?? '未配置同步';
      case SyncPhase.idle:
        return '尚未同步';
      case SyncPhase.syncing:
        return '同步中…';
      case SyncPhase.success:
        final time = controller.lastSuccessAt;
        if (time == null) {
          return '同步成功';
        }
        final local = time.toLocal();
        final hh = local.hour.toString().padLeft(2, '0');
        final mm = local.minute.toString().padLeft(2, '0');
        return '已同步 $hh:$mm';
      case SyncPhase.failed:
        return controller.message ?? '同步失败';
      case SyncPhase.conflict:
        return '有卡片需要处理冲突';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final phase = controller.phase;
        final dotColor = switch (phase) {
          SyncPhase.success => FluentColors.success,
          SyncPhase.failed => FluentColors.error,
          SyncPhase.conflict => FluentColors.caution,
          SyncPhase.syncing => FluentColors.primary,
          SyncPhase.unconfigured => FluentColors.textDisabled,
          SyncPhase.idle => FluentColors.textDisabled,
        };
        final labelColor = phase == SyncPhase.failed
            ? FluentColors.error
            : FluentColors.textPrimary;
        final canSync =
            phase != SyncPhase.syncing && phase != SyncPhase.conflict;
        return Container(
          width: expand ? double.infinity : null,
          constraints: expand ? null : const BoxConstraints(maxWidth: 330),
          padding: const EdgeInsets.fromLTRB(12, 2, 2, 2),
          decoration: BoxDecoration(
            color: FluentColors.white,
            borderRadius: BorderRadius.circular(FluentRadius.pill),
            border: Border.all(color: FluentColors.divider),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _label(),
                  key: const ValueKey('sync-status-text'),
                  softWrap: true,
                  style: FluentType.label.copyWith(color: labelColor),
                ),
              ),
              const SizedBox(width: 2),
              FluentButton(
                key: const ValueKey('sync-now-button'),
                variant: FluentButtonVariant.link,
                dense: true,
                onPressed: canSync
                    ? () => controller.syncNow(manual: true)
                    : null,
                child: const Text('立即同步'),
              ),
            ],
          ),
        );
      },
    );
  }
}
