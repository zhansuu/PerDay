import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../domain/records.dart';
import 'actions.dart';
import 'asset_icons.dart';
import 'widgets.dart';

class ConflictsPanel extends StatelessWidget {
  const ConflictsPanel({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.conflicts.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            title: '需要处理的同步冲突',
            subtitle: '不同设备同时修改资产时，保留双方版本供你选择',
            trailing: StatePill(
              label: '${controller.conflicts.length} 项',
              icon: Icons.merge_type,
              color: scheme.error,
            ),
          ),
          const SizedBox(height: 20),
          for (var index = 0; index < controller.conflicts.length; index++) ...[
            if (index > 0) const Divider(height: 23),
            Row(
              children: [
                AssetIconWidget(
                  iconKey:
                      (controller.conflicts[index].local.data['iconKey']
                          as String?) ??
                      '',
                  name: _recordName(controller.conflicts[index].local),
                  category:
                      (controller.conflicts[index].local.data['category']
                          as String?) ??
                      '其他',
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _recordName(controller.conflicts[index].local),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '资产冲突',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => showConflictChoice(
                    context,
                    controller,
                    controller.conflicts[index],
                  ),
                  child: const Text('查看版本'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showConflictChoice(
  BuildContext context,
  AppController controller,
  SyncConflict conflict,
) async {
  final useRemote = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('处理「${_recordName(conflict.local)}」'),
      content: SizedBox(
        width: 740,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .65,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '请选择要保留的版本。处理结果会在下次同步时传播到其它设备。',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final local = _RecordSummary(
                      label: '本机版本',
                      record: conflict.local,
                    );
                    final remote = _RecordSummary(
                      label: '远端版本',
                      record: conflict.remote,
                    );
                    if (constraints.maxWidth > 560) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: local),
                          const SizedBox(width: 16),
                          Expanded(child: remote),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [local, const SizedBox(height: 16), remote],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('稍后处理'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('保留本机版本'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('采用远端版本'),
        ),
      ],
    ),
  );
  if (useRemote != null && context.mounted) {
    await runUiAction(
      context,
      controller,
      () => controller.resolveConflict(conflict.id, useRemote: useRemote),
    );
  }
}

String _recordName(RecordEnvelope record) {
  final name = record.data['name'];
  if (name is String && name.isNotEmpty) return name;
  return '资产';
}

class _RecordSummary extends StatelessWidget {
  const _RecordSummary({required this.label, required this.record});
  final String label;
  final RecordEnvelope record;

  @override
  Widget build(BuildContext context) {
    final data = record.data;
    final currency = (data['currency'] as String?) ?? 'CNY';
    final fields = <MapEntry<String, String>>[
      MapEntry('名称', _recordName(record)),
      if (data['category'] is String)
        MapEntry('分类', data['category'] as String),
      if (data['provider'] is String && (data['provider'] as String).isNotEmpty)
        MapEntry('服务商', data['provider'] as String),
      if (data['startedOn'] is String)
        MapEntry('开通日期', data['startedOn'] as String),
      if (data['cycle'] is String)
        MapEntry('付费周期', switch (data['cycle']) {
          'monthly' => '月付',
          'quarterly' => '三月付',
          'yearly' => '年付',
          'once' => '一次性',
          _ => '未设置',
        }),
      if (data['purchaseAmountMinor'] is int)
        MapEntry('购买价格', money(data['purchaseAmountMinor'] as int, currency)),
      if (data['renewalAmountMinor'] is int)
        MapEntry('续费价格', money(data['renewalAmountMinor'] as int, currency)),
      if (data['status'] is String)
        MapEntry('状态', data['status'] == 'active' ? '使用中' : '已暂停'),
      if (data['pausedOn'] is String)
        MapEntry('暂停日期', data['pausedOn'] as String),
      if (data['notes'] is String && (data['notes'] as String).isNotEmpty)
        MapEntry('备注', data['notes'] as String),
    ];
    return AppCard(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            '${dateLabel(record.updatedAt.toLocal())} ${dateTimeLabel(record.updatedAt).split(' ').last}',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 15),
          if (record.deleted)
            StatePill(
              label: '此版本已删除',
              color: Theme.of(context).colorScheme.error,
              icon: Icons.delete_outline,
            )
          else
            for (final field in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      field.key,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      field.value,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
