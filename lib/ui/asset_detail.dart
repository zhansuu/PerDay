import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_controller.dart';
import '../domain/billing.dart';
import '../domain/models.dart';
import 'actions.dart';
import 'asset_icons.dart';
import 'widgets.dart';

Future<void> showAssetDetail(
  BuildContext context,
  AppController controller,
  Asset asset,
) => showDialog<void>(
  context: context,
  builder: (_) => AssetDetailDialog(
    controller: controller,
    asset: asset,
    actionContext: context,
  ),
);

class AssetDetailDialog extends StatelessWidget {
  const AssetDetailDialog({
    super.key,
    required this.controller,
    required this.asset,
    required this.actionContext,
  });

  final AppController controller;
  final Asset asset;
  final BuildContext actionContext;

  @override
  Widget build(BuildContext context) {
    final today = controller.today;
    final scheme = Theme.of(context).colorScheme;
    final paused = asset.status == AssetStatus.paused;
    final history = BillingEngine.billingHistory(asset, today);
    final totalSpent = BillingEngine.totalSpentMinor(asset, today);
    final daysUsed = BillingEngine.daysUsed(asset, today);
    final nextRenewal = BillingEngine.nextRenewalDate(asset, today);
    final dailyCost = BillingEngine.dailyCostMinor(asset);
    final refDailyCost = BillingEngine.referenceDailyCostMinor(asset);
    final height = math.min(780.0, MediaQuery.sizeOf(context).height - 48);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 680,
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 14, 18),
              child: Row(
                children: [
                  AssetIconWidget(
                    iconKey: asset.iconKey,
                    name: asset.name,
                    category: asset.category,
                    provider: asset.provider,
                    size: 48,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          asset.name,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          asset.provider.isEmpty
                              ? asset.category
                              : '${asset.category} · ${asset.provider}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatePill(
                    label: assetStatusLabel(asset.status),
                    color: paused ? scheme.onSurfaceVariant : scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ResponsivePair(
                      first: _DetailStat(
                        label: '每日成本',
                        value: paused
                            ? '已暂停'
                            : asset.cycle == BillingCycle.once
                            ? '—'
                            : money(
                                dailyCost,
                                asset.currency,
                                approximate: true,
                              ),
                        caption: paused && asset.cycle != BillingCycle.once
                            ? '原约 ${money(refDailyCost, asset.currency)} / 天'
                            : null,
                      ),
                      second: _DetailStat(
                        label: '累计支出',
                        value: money(totalSpent, asset.currency),
                      ),
                    ),
                    const SizedBox(height: 22),
                    ResponsivePair(
                      first: _DetailStat(
                        label: '开通日期',
                        value: dateLabel(asset.startedOn),
                        small: true,
                      ),
                      second: _DetailStat(
                        label: '已使用时间',
                        value: '$daysUsed 天',
                        small: true,
                      ),
                    ),
                    const SizedBox(height: 22),
                    ResponsivePair(
                      first: _DetailStat(
                        label: '续费周期',
                        value: cycleLabel(asset.cycle),
                        small: true,
                      ),
                      second: _DetailStat(
                        label: '下次续费',
                        value: nextRenewal == null
                            ? '—'
                            : dateLabel(nextRenewal),
                        small: true,
                      ),
                    ),
                    const SizedBox(height: 22),
                    ResponsivePair(
                      first: _DetailStat(
                        label: '购买价格',
                        value: money(asset.purchaseAmountMinor, asset.currency),
                        small: true,
                      ),
                      second: _DetailStat(
                        label: '续费价格',
                        value: asset.cycle == BillingCycle.once
                            ? '—'
                            : money(asset.renewalAmountMinor, asset.currency),
                        small: true,
                      ),
                    ),
                    if (asset.managementUrl.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        '管理入口',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        children: [
                          SelectableText(
                            asset.managementUrl,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.primary,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              final uri = Uri.tryParse(asset.managementUrl);
                              if (uri == null ||
                                  !['http', 'https'].contains(uri.scheme) ||
                                  uri.host.isEmpty ||
                                  uri.userInfo.isNotEmpty) {
                                return;
                              }
                              final opened = await launchUrl(
                                uri,
                                mode: LaunchMode.platformDefault,
                              );
                              if (!opened && actionContext.mounted) {
                                ScaffoldMessenger.of(
                                  actionContext,
                                ).showSnackBar(
                                  const SnackBar(content: Text('无法打开此地址。')),
                                );
                              }
                            },
                            icon: const Icon(Icons.open_in_new, size: 15),
                            label: const Text('打开'),
                          ),
                        ],
                      ),
                    ],
                    if (asset.notes.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(
                        '备注',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        asset.notes,
                        style: const TextStyle(height: 1.6),
                      ),
                    ],
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 18),
                    SectionHeading(
                      title: '周期记录',
                      subtitle: '根据开通日期与周期自动推算（共 ${history.length} 期）',
                    ),
                    const SizedBox(height: 18),
                    if (history.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          '尚未到开通日期，暂无周期消费记录。',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    else
                      ...history.map((entry) => _TimelineRow(entry: entry)),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      removeAsset(actionContext, controller, asset);
                    },
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('删除'),
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          toggleAssetPause(actionContext, controller, asset);
                        },
                        icon: Icon(
                          paused
                              ? Icons.play_circle_outline
                              : Icons.pause_circle_outline,
                          size: 17,
                        ),
                        label: Text(paused ? '恢复使用' : '暂停服务'),
                      ),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          editAsset(actionContext, controller, asset: asset);
                        },
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('编辑'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailStat extends StatelessWidget {
  const _DetailStat({
    required this.label,
    required this.value,
    this.small = false,
    this.caption,
  });

  final String label, value;
  final bool small;
  final String? caption;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        value,
        style: TextStyle(
          fontSize: small ? 16 : 25,
          fontWeight: FontWeight.w700,
        ),
      ),
      if (caption != null) ...[
        const SizedBox(height: 3),
        Text(
          caption!,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ],
  );
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.entry});

  final BillingEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: entry.isInitial ? scheme.secondary : scheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 1,
                    margin: const EdgeInsets.only(top: 5),
                    color: scheme.outlineVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 5, bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateLabel(entry.date),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${entry.label} · ${money(entry.amountMinor, entry.currency)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
