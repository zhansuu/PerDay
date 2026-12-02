import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_settings.dart';
import 'actions.dart';
import 'widgets.dart';

class WebDavPanel extends StatefulWidget {
  const WebDavPanel({super.key, required this.controller});
  final AppController controller;

  @override
  State<WebDavPanel> createState() => _WebDavPanelState();
}

class _WebDavPanelState extends State<WebDavPanel> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _server, _username, _password, _passphrase;
  bool _showPassword = false, _showPassphrase = false, _busy = false;
  late bool _allowInsecure, _autoSync;

  @override
  void initState() {
    super.initState();
    final settings = widget.controller.syncSettings;
    _server = TextEditingController(text: settings?.serverUrl ?? '');
    _username = TextEditingController(text: settings?.username ?? '');
    _password = TextEditingController(text: settings?.password ?? '');
    _passphrase = TextEditingController(text: settings?.passphrase ?? '');
    _allowInsecure = settings?.allowInsecure ?? false;
    _autoSync = settings?.autoSync ?? true;
  }

  @override
  void dispose() {
    for (final controller in [_server, _username, _password, _passphrase]) {
      controller.dispose();
    }
    super.dispose();
  }

  SyncSettings get _settings => SyncSettings(
    serverUrl: _server.text.trim(),
    username: _username.text.trim(),
    password: _password.text,
    passphrase: _passphrase.text,
    allowInsecure: _allowInsecure,
    autoSync: _autoSync,
  );

  Future<void> _perform({required bool save}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await runUiAction(
        context,
        widget.controller,
        () => save
            ? widget.controller.saveSyncSettings(_settings)
            : widget.controller.testConnection(_settings),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final scheme = Theme.of(context).colorScheme;
    final busy = _busy || controller.isSyncing;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            title: 'WebDAV 同步',
            subtitle: '连接你自己的网盘或 NAS，无需注册项目账号',
            trailing: StatePill(
              label: controller.syncSettings == null ? '尚未配置' : '已配置',
              icon: Icons.cloud_outlined,
              color: controller.syncSettings == null
                  ? scheme.onSurfaceVariant
                  : scheme.primary,
            ),
          ),
          const SizedBox(height: 23),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _server,
                  maxLength: 2048,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'WebDAV 目录地址',
                    hintText: 'https://dav.example.com/dav/',
                    prefixIcon: Icon(Icons.link),
                    helperText: '填写已有目录的完整地址，应用会创建自己的子目录',
                    counterText: '',
                  ),
                  validator: (value) {
                    final uri = Uri.tryParse(value?.trim() ?? '');
                    if (uri == null ||
                        uri.host.isEmpty ||
                        !uri.hasAuthority ||
                        uri.userInfo.isNotEmpty ||
                        uri.hasQuery ||
                        uri.hasFragment) {
                      return '请输入完整有效的 WebDAV 目录地址';
                    }
                    if (uri.scheme == 'http' && !_allowInsecure) {
                      return 'HTTP 地址需要开启下方的允许选项';
                    }
                    if (!['http', 'https'].contains(uri.scheme)) {
                      return '地址需要使用 HTTP 或 HTTPS';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _username,
                  maxLength: 256,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'WebDAV 用户名',
                    hintText: '服务不需要认证时可留空',
                    prefixIcon: Icon(Icons.person_outline),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _password,
                  maxLength: 1024,
                  obscureText: !_showPassword,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'WebDAV 密码 / 应用密码',
                    prefixIcon: const Icon(Icons.lock_outline),
                    counterText: '',
                    suffixIcon: IconButton(
                      tooltip: _showPassword ? '隐藏密码' : '显示密码',
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _passphrase,
                  maxLength: 1024,
                  obscureText: !_showPassphrase,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: '同步口令',
                    hintText: '至少 8 个字符，所有设备填写相同口令',
                    prefixIcon: const Icon(Icons.key_outlined),
                    counterText: '',
                    suffixIcon: IconButton(
                      tooltip: _showPassphrase ? '隐藏同步口令' : '显示同步口令',
                      onPressed: () =>
                          setState(() => _showPassphrase = !_showPassphrase),
                      icon: Icon(
                        _showPassphrase
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: (value) => value == null || value.length < 8
                      ? '同步口令至少需要 8 个字符'
                      : null,
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.primary.withAlpha(14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.enhanced_encryption_outlined,
                        color: scheme.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '同步口令用于加密远端数据，与网盘登录密码可以不同。其它设备连接同一目录时，必须填写相同口令。请妥善保存，项目没有口令找回服务。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.65,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动同步'),
                  subtitle: const Text('启动、回到前台及修改后尝试同步'),
                  value: _autoSync,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _autoSync = value),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('允许 HTTP 连接'),
                  subtitle: const Text('适用于受信任局域网中的 WebDAV 服务'),
                  value: _allowInsecure,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _allowInsecure = value),
                ),
                const SizedBox(height: 17),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : () => _perform(save: true),
                      icon: const Icon(Icons.save_outlined, size: 17),
                      label: const Text('保存设置'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _perform(save: false),
                      icon: const Icon(Icons.wifi_tethering, size: 17),
                      label: const Text('测试连接'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy || controller.syncSettings == null
                          ? null
                          : () => runUiAction(
                              context,
                              controller,
                              controller.synchronize,
                            ),
                      icon: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync, size: 17),
                      label: const Text('双向同步'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy || controller.syncSettings == null
                          ? null
                          : () => runUiAction(
                              context,
                              controller,
                              () => controller.synchronize(
                                direction: SyncDirection.uploadOnly,
                              ),
                            ),
                      icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                      label: const Text('保存到云端'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy || controller.syncSettings == null
                          ? null
                          : () => runUiAction(
                              context,
                              controller,
                              () => controller.synchronize(
                                direction: SyncDirection.downloadOnly,
                              ),
                            ),
                      icon: const Icon(Icons.cloud_download_outlined, size: 17),
                      label: const Text('从云端读取'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '双向同步会合并双端变更；「保存到云端」仅上传本机更改；「从云端读取」仅拉取云端数据到本地。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Divider(),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Text(
                '上次成功同步：${dateTimeLabel(controller.lastSyncAt)}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              if (controller.syncSettings != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final confirmed = await confirmAction(
                            context,
                            title: '移除本机同步设置？',
                            description: '本地数据和 WebDAV 中已有文件保留。此设备将停止自动同步。',
                            action: '移除设置',
                            destructive: false,
                          );
                          if (!confirmed || !context.mounted) return;
                          await runUiAction(
                            context,
                            controller,
                            controller.clearSyncSettings,
                          );
                          if (!mounted || controller.error != null) return;
                          setState(() {
                            _server.clear();
                            _username.clear();
                            _password.clear();
                            _passphrase.clear();
                            _autoSync = true;
                            _allowInsecure = false;
                          });
                        },
                  child: const Text('移除本机配置'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
