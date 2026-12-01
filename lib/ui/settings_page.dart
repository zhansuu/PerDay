import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_controller.dart';
import '../app_info.dart';
import 'actions.dart';
import 'conflicts_panel.dart';
import 'webdav_panel.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (controller.conflicts.isNotEmpty) ...[
        ConflictsPanel(controller: controller),
        const SizedBox(height: 22),
      ],
      WebDavPanel(controller: controller),
      const SizedBox(height: 22),
      _PreferencesPanel(controller: controller),
      const SizedBox(height: 22),
      _DataPanel(controller: controller),
      const SizedBox(height: 22),
      _AboutPanel(controller: controller),
    ],
  );
}

class _AboutPanel extends StatelessWidget {
  const _AboutPanel({required this.controller});
  final AppController controller;

  Future<void> _openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !['https', 'http'].contains(uri.scheme)) return;
    final opened = await launchUrl(uri, mode: LaunchMode.platformDefault);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开此链接。')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final details = <(String, String)>[
      ('开源仓库', AppInfo.githubDisplay),
      ('编写语言', AppInfo.languageAndFramework),
      ('本地存储', AppInfo.storageTech),
      ('同步加密', AppInfo.syncTech),
      ('开源协议', AppInfo.license),
      ('隐私原则', AppInfo.privacyNote),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PerDayLogo(size: 52),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Text(
                          '关于 ${AppInfo.appName}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        StatePill(
                          label: 'v${AppInfo.version}',
                          color: scheme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppInfo.tagline,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.6,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 16),
          for (var i = 0; i < details.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _AboutRow(label: details[i].$1, value: details[i].$2),
          ],
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openUrl(context, AppInfo.githubUrl),
                icon: const Icon(Icons.code_rounded, size: 17),
                label: const Text('GitHub 仓库'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openUrl(context, AppInfo.githubIssuesUrl),
                icon: const Icon(Icons.bug_report_outlined, size: 17),
                label: const Text('反馈问题'),
              ),
              TextButton.icon(
                onPressed: () async {
                  final confirmed = await confirmAction(
                    context,
                    title: '添加示例数据？',
                    description: '会添加联通套餐、ChatGPT、DeepSeek、百度网盘等示例资产，已有数据保留。',
                    action: '添加示例',
                    destructive: false,
                  );
                  if (confirmed && context.mounted) {
                    await runUiAction(
                      context,
                      controller,
                      controller.loadDemoData,
                    );
                  }
                },
                icon: const Icon(Icons.play_circle_outline, size: 17),
                label: const Text('添加示例数据'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _PreferencesPanel extends StatelessWidget {
  const _PreferencesPanel({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(title: '显示与提醒', subtitle: '这些偏好保存在当前设备'),
        const SizedBox(height: 23),
        ResponsivePair(
          first: SelectField<ThemeMode>(
            label: '主题',
            value: controller.themeMode,
            items: const [
              DropdownMenuItem(value: ThemeMode.system, child: Text('跟随系统')),
              DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
              DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
            ],
            onChanged: (value) {
              if (value != null) {
                runUiAction(
                  context,
                  controller,
                  () => controller.setThemeMode(value),
                );
              }
            },
          ),
          second: SelectField<String>(
            label: '默认统计币种',
            value: controller.displayCurrency,
            items: {...appCurrencies, controller.displayCurrency}
                .map(
                  (currency) =>
                      DropdownMenuItem(value: currency, child: Text(currency)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                runUiAction(
                  context,
                  controller,
                  () => controller.setDisplayCurrency(value),
                );
              }
            },
          ),
        ),
        const SizedBox(height: 16),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: controller.notificationsEnabled,
          title: const Text('续费提醒'),
          subtitle: const Text('在周期资产续费前通过设备本地通知提醒'),
          onChanged: (value) => runUiAction(
            context,
            controller,
            () => controller.setNotificationsEnabled(value),
          ),
        ),
        Text(
          '手机后台同步由系统调度；打开应用或回到前台时会更新同步状态和提醒。',
          style: TextStyle(
            fontSize: 12,
            height: 1.6,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _DataPanel extends StatelessWidget {
  const _DataPanel({required this.controller});
  final AppController controller;

  Future<void> _import(BuildContext context, {required bool csv}) async {
    final confirmed = await confirmAction(
      context,
      title: csv ? '导入 CSV 数据？' : '恢复 JSON 备份？',
      description: '导入内容会与现有数据合并，并作为本机变更参与后续同步。请先导出备份。',
      action: '选择文件',
      destructive: false,
    );
    if (confirmed && context.mounted) {
      await runUiAction(
        context,
        controller,
        csv ? controller.importCsv : controller.importBackup,
      );
    }
  }

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(title: '导入、导出与备份', subtitle: '历史备份可用于恢复误删数据'),
        const SizedBox(height: 24),
        _TransferRow(
          title: 'JSON 备份',
          subtitle: '包含全部资产数据与历史版本，WebDAV 凭据留在本机',
          exportLabel: '导出备份',
          importLabel: '恢复备份',
          onExport: () =>
              runUiAction(context, controller, controller.exportBackup),
          onImport: () => _import(context, csv: false),
        ),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 20),
        _TransferRow(
          title: 'CSV 数据',
          subtitle: '便于用电子表格整理和交换数据',
          exportLabel: '导出 CSV',
          importLabel: '导入 CSV',
          onExport: () =>
              runUiAction(context, controller, controller.exportCsv),
          onImport: () => _import(context, csv: true),
        ),
      ],
    ),
  );
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({
    required this.title,
    required this.subtitle,
    required this.exportLabel,
    required this.importLabel,
    required this.onExport,
    required this.onImport,
  });
  final String title, subtitle, exportLabel, importLabel;
  final VoidCallback onExport, onImport;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final label = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 7),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
      final buttons = Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          OutlinedButton.icon(
            onPressed: onExport,
            icon: const Icon(Icons.download_outlined, size: 17),
            label: Text(exportLabel),
          ),
          OutlinedButton.icon(
            onPressed: onImport,
            icon: const Icon(Icons.upload_outlined, size: 17),
            label: Text(importLabel),
          ),
        ],
      );
      if (constraints.maxWidth > 720) {
        return Row(
          children: [
            Expanded(child: label),
            const SizedBox(width: 20),
            buttons,
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label, const SizedBox(height: 17), buttons],
      );
    },
  );
}
