import 'package:flutter/cupertino.dart';

import '../data/secret_store.dart';
import '../data/sync_config_store.dart';
import '../data/update_service.dart';
import 'app_update_section.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_input.dart';
import 'fluent/fluent_tokens.dart';

class SyncSettingsPage extends StatefulWidget {
  const SyncSettingsPage({
    super.key,
    required this.configStore,
    required this.secretStore,
    required this.onSaved,
    this.updateService,
  });

  final SyncConfigStore configStore;
  final SecretStore secretStore;
  final Future<void> Function() onSaved;
  final AppUpdateService? updateService;

  @override
  State<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends State<SyncSettingsPage> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _hasSavedToken = false;
  String? _error;
  late final AppUpdateService _updateService;
  late final bool _ownsUpdateService;

  @override
  void initState() {
    super.initState();
    _ownsUpdateService = widget.updateService == null;
    _updateService = widget.updateService ?? GitHubUpdateService();
    _load();
  }

  Future<void> _load() async {
    final config = await widget.configStore.load();
    final token = await widget.secretStore.readToken();
    if (!mounted) {
      return;
    }
    setState(() {
      _urlController.text = config?.repoUrl ?? '';
      _usernameController.text = config?.username ?? '';
      _hasSavedToken = token != null && token.isNotEmpty;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _tokenController.dispose();
    if (_ownsUpdateService) {
      _updateService.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final url = _urlController.text.trim();
    final username = _usernameController.text.trim();
    final enteredToken = _tokenController.text.trim();
    final parsed = Uri.tryParse(url);
    if (!url.startsWith('https://') || parsed == null || parsed.host.isEmpty) {
      setState(() => _error = '仓库地址必须以 https:// 开头');
      return;
    }
    if (username.isEmpty) {
      setState(() => _error = '请填写 Gitee 用户名');
      return;
    }
    if (enteredToken.isEmpty && !_hasSavedToken) {
      setState(() => _error = '请填写访问令牌');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.configStore.save(
        SyncConfig(repoUrl: url, username: username),
      );
      if (enteredToken.isNotEmpty) {
        await widget.secretStore.writeToken(enteredToken);
      }
      await widget.onSaved();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '保存失败：$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: FluentColors.page,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: FluentColors.page,
        border: const Border(
          bottom: BorderSide(color: FluentColors.divider, width: 1),
        ),
        leading: const CupertinoNavigationBarBackButton(
          previousPageTitle: '板子',
        ),
        middle: const Text('设置', style: FluentType.subheading),
      ),
      child: SafeArea(
        child: _loading
            ? const Center(
                child: CupertinoActivityIndicator(color: FluentColors.primary),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: FluentLayout.formMaxWidth,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(FluentLayout.pagePadding),
                    children: [
                      Text(
                        '云端同步',
                        style: FluentType.subheading.copyWith(
                          color: FluentColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: FluentSpacing.sm),
                      Text(
                        '使用 Gitee 私有仓库同步这一块板子。访问令牌只保存在 Windows 安全存储中。',
                        style: FluentType.body.copyWith(
                          color: FluentColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: FluentSpacing.xl),
                      const _FieldLabel('仓库 HTTPS 地址'),
                      FluentInput(
                        fieldKey: const ValueKey('settings-url'),
                        controller: _urlController,
                        placeholder: 'https://gitee.com/用户名/仓库.git',
                      ),
                      const SizedBox(height: FluentSpacing.lg),
                      const _FieldLabel('Gitee 用户名'),
                      FluentInput(
                        fieldKey: const ValueKey('settings-username'),
                        controller: _usernameController,
                        placeholder: 'Gitee 用户名',
                      ),
                      const SizedBox(height: FluentSpacing.lg),
                      const _FieldLabel('访问令牌'),
                      FluentInput(
                        fieldKey: const ValueKey('settings-token'),
                        controller: _tokenController,
                        obscureText: true,
                        placeholder: _hasSavedToken ? '已保存，留空保持不变' : '访问令牌',
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: FluentSpacing.md),
                        Text(
                          _error!,
                          key: const ValueKey('settings-error'),
                          style: FluentType.caption.copyWith(
                            color: FluentColors.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: FluentSpacing.xl),
                      FluentButton(
                        key: const ValueKey('settings-save'),
                        variant: FluentButtonVariant.primary,
                        expand: true,
                        onPressed: _saving ? null : _save,
                        child: Text(_saving ? '正在保存…' : '保存并同步'),
                      ),
                      const SizedBox(height: FluentSpacing.xxl),
                      const SizedBox(
                        height: 1,
                        child: ColoredBox(color: FluentColors.divider),
                      ),
                      const SizedBox(height: FluentSpacing.xl),
                      AppUpdateSection(service: _updateService),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: FluentSpacing.sm,
        left: FluentSpacing.xs,
      ),
      child: Text(
        text,
        style: FluentType.label.copyWith(color: FluentColors.textPrimary),
      ),
    );
  }
}
