import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../domain/billing.dart';
import '../domain/models.dart';
import 'actions.dart';
import 'asset_detail.dart';
import 'asset_icons.dart';
import 'widgets.dart';

class AssetsPage extends StatefulWidget {
  const AssetsPage({super.key, required this.controller});
  final AppController controller;

  @override
  State<AssetsPage> createState() => _AssetsPageState();
}

class _AssetsPageState extends State<AssetsPage> {
  final _search = TextEditingController();
  String _category = '', _status = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final allAssets = controller.assets;
    final activeCount = allAssets
        .where((asset) => asset.status == AssetStatus.active)
        .length;
    final pausedCount = allAssets.length - activeCount;

    final query = _search.text.trim().toLowerCase();
    final filtered = allAssets
        .where(
          (asset) =>
              (_category.isEmpty || asset.category == _category) &&
              (_status.isEmpty || asset.status.name == _status) &&
              (query.isEmpty ||
                  '${asset.name} ${asset.category} ${asset.provider} ${asset.notes}'
                      .toLowerCase()
                      .contains(query)),
        )
        .toList();

    final grouped = <String, List<Asset>>{};
    for (final asset in filtered) {
      grouped.putIfAbsent(asset.category, () => []).add(asset);
    }
    final groups = grouped.keys.toList()
      ..sort((a, b) {
        final ai = appCategories.indexOf(a), bi = appCategories.indexOf(b);
        final order = (ai < 0 ? 99 : ai).compareTo(bi < 0 ? 99 : bi);
        return order == 0 ? a.compareTo(b) : order;
      });
    for (final items in grouped.values) {
      items.sort((a, b) {
        if (a.status != b.status) {
          return a.status == AssetStatus.active ? -1 : 1;
        }
        return a.name.compareTo(b.name);
      });
    }

    final categories = {
      ...appCategories,
      ...allAssets.map((asset) => asset.category),
      if (_category.isNotEmpty) _category,
    }.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CostSummaryCard(
          controller: controller,
          activeCount: activeCount,
          pausedCount: pausedCount,
        ),
        const SizedBox(height: 20),
        if (allAssets.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.layers_outlined,
              title: '添加你的第一项资产或服务',
              description: '只需填写服务名称、开通日期、周期及购买/续费价格，即可自动汇总每日与每月成本，并随时暂停。',
              action: FilledButton.icon(
                onPressed: () => editAsset(context, controller),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新增资产'),
              ),
              secondaryAction: TextButton(
                onPressed: () async {
                  final confirmed = await confirmAction(
                    context,
                    title: '添加示例数据？',
                    description:
                        '会添加联通套餐、ChatGPT、DeepSeek、百度网盘等示例资产，方便预览界面，之后可逐项修改或删除。',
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
                child: const Text('先用示例数据体验'),
              ),
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final searchField = TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: '搜索服务名称、分类或备注',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空搜索',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
              );
              final categoryField = SelectField<String>(
                label: '分类',
                value: _category,
                items: [
                  const DropdownMenuItem(value: '', child: Text('全部分类')),
                  ...categories.map(
                    (category) => DropdownMenuItem(
                      value: category,
                      child: Text(category),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _category = value ?? ''),
              );
              final statusField = SelectField<String>(
                label: '状态',
                value: _status,
                items: const [
                  DropdownMenuItem(value: '', child: Text('全部状态')),
                  DropdownMenuItem(value: 'active', child: Text('使用中')),
                  DropdownMenuItem(value: 'paused', child: Text('已暂停')),
                ],
                onChanged: (value) => setState(() => _status = value ?? ''),
              );
              if (constraints.maxWidth > 720) {
                return Row(
                  children: [
                    Expanded(child: searchField),
                    const SizedBox(width: 12),
                    SizedBox(width: 150, child: categoryField),
                    const SizedBox(width: 12),
                    SizedBox(width: 140, child: statusField),
                  ],
                );
              }
              return Column(
                children: [
                  searchField,
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: categoryField),
                      const SizedBox(width: 12),
                      Expanded(child: statusField),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          if (filtered.isEmpty)
            const AppCard(
              child: EmptyState(
                icon: Icons.search_off,
                title: '没有符合条件的资产',
                description: '尝试清空搜索关键词或调整分类与状态筛选。',
              ),
            )
          else
            for (final category in groups) ...[
              _CategoryAssetCard(
                controller: controller,
                category: category,
                items: grouped[category]!,
              ),
              const SizedBox(height: 16),
            ],
          const SizedBox(height: 6),
          Text(
            '每日总成本与每月平均成本按「使用中」资产的续费价格折算；已暂停或一次性买断资产不计入周期成本。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              height: 1.6,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _CostSummaryCard extends StatelessWidget {
  const _CostSummaryCard({
    required this.controller,
    required this.activeCount,
    required this.pausedCount,
  });

  final AppController controller;
  final int activeCount;
  final int pausedCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dailyTotals = <String, double>{};
    final monthlyTotals = <String, double>{};
    for (final asset in controller.assets) {
      final daily = BillingEngine.dailyCostMinor(asset);
      final monthly = BillingEngine.monthlyCostMinor(asset);
      if (daily > 0 || monthly > 0) {
        dailyTotals.update(
          asset.currency,
          (v) => v + daily,
          ifAbsent: () => daily,
        );
        monthlyTotals.update(
          asset.currency,
          (v) => v + monthly,
          ifAbsent: () => monthly,
        );
      }
    }

    final currencies = dailyTotals.keys.toList()
      ..sort((a, b) {
        if (a == controller.displayCurrency) return -1;
        if (b == controller.displayCurrency) return 1;
        return a.compareTo(b);
      });
    final primaryCurrency = currencies.isNotEmpty
        ? currencies.first
        : controller.displayCurrency;
    final primaryDaily = dailyTotals[primaryCurrency] ?? 0;
    final primaryMonthly = monthlyTotals[primaryCurrency] ?? 0;
    final extraCurrencies = currencies.skip(1).toList();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Text(
                '我的长期支出',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              StatePill(
                label: pausedCount == 0
                    ? '使用中 $activeCount 项'
                    : '使用中 $activeCount 项 · 已暂停 $pausedCount 项',
                color: scheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 22),
          ResponsivePair(
            first: _SummaryMetric(
              label: '每日总成本',
              value: money(primaryDaily, primaryCurrency),
              emphasized: true,
              extraValues: [
                for (final code in extraCurrencies)
                  money(dailyTotals[code] ?? 0, code),
              ],
            ),
            second: _SummaryMetric(
              label: '每月平均成本',
              value: money(primaryMonthly, primaryCurrency),
              emphasized: false,
              extraValues: [
                for (final code in extraCurrencies)
                  money(monthlyTotals[code] ?? 0, code),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.emphasized,
    required this.extraValues,
  });

  final String label;
  final String value;
  final bool emphasized;
  final List<String> extraValues;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        FittedBox(
          alignment: Alignment.centerLeft,
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: emphasized ? scheme.primary : scheme.onSurface,
            ),
          ),
        ),
        if (extraValues.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            '+ ${extraValues.join('  ·  ')}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _CategoryAssetCard extends StatelessWidget {
  const _CategoryAssetCard({
    required this.controller,
    required this.category,
    required this.items,
  });

  final AppController controller;
  final String category;
  final List<Asset> items;

  @override
  Widget build(BuildContext context) {
    final activeCurrencies = items
        .where(
          (a) => a.status == AssetStatus.active && a.cycle != BillingCycle.once,
        )
        .map((a) => a.currency)
        .toSet();
    final String? subtotalLabel;
    if (activeCurrencies.length == 1) {
      final code = activeCurrencies.first;
      final sum = items.fold<double>(
        0,
        (total, item) => total + BillingEngine.dailyCostMinor(item),
      );
      subtotalLabel = '${money(sum, code)} / 天';
    } else {
      subtotalLabel = null;
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            title: category,
            subtitle: '${items.length} 项服务',
            trailing: subtotalLabel == null
                ? null
                : StatePill(
                    label: subtotalLabel,
                    color: categoryColor(category),
                  ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  children: [
                    for (var index = 0; index < items.length; index++) ...[
                      if (index > 0) const Divider(height: 22),
                      _MobileAssetRow(
                        controller: controller,
                        asset: items[index],
                      ),
                    ],
                  ],
                );
              }
              return _DesktopAssetTable(controller: controller, items: items);
            },
          ),
        ],
      ),
    );
  }
}

class _DesktopAssetTable extends StatelessWidget {
  const _DesktopAssetTable({required this.controller, required this.items});

  final AppController controller;
  final List<Asset> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final headerStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Expanded(flex: 4, child: Text('项目', style: headerStyle)),
              Expanded(flex: 2, child: Text('每天', style: headerStyle)),
              Expanded(flex: 3, child: Text('续费周期 / 价格', style: headerStyle)),
              Expanded(flex: 2, child: Text('开通日期', style: headerStyle)),
              SizedBox(
                width: 100,
                child: Text('操作', textAlign: TextAlign.end, style: headerStyle),
              ),
            ],
          ),
        ),
        for (final asset in items) ...[
          Divider(height: 1, color: scheme.outlineVariant.withAlpha(110)),
          _DesktopAssetRow(controller: controller, asset: asset),
        ],
      ],
    );
  }
}

class _DesktopAssetRow extends StatelessWidget {
  const _DesktopAssetRow({required this.controller, required this.asset});

  final AppController controller;
  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paused = asset.status == AssetStatus.paused;
    final today = controller.today;
    final days = BillingEngine.daysUsed(asset, today);
    final daily = BillingEngine.dailyCostMinor(asset);
    final priceText = asset.cycle == BillingCycle.once
        ? '${money(asset.purchaseAmountMinor, asset.currency)} 买断'
        : '${money(asset.renewalAmountMinor, asset.currency)}/${cycleUnit(asset.cycle)}';
    final showFirstPurchase =
        asset.cycle != BillingCycle.once &&
        asset.purchaseAmountMinor != asset.renewalAmountMinor;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showAssetDetail(context, controller, asset),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Opacity(
          opacity: paused ? 0.65 : 1,
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    AssetIconWidget(
                      iconKey: asset.iconKey,
                      name: asset.name,
                      category: asset.category,
                      provider: asset.provider,
                      size: 36,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  asset.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (paused) ...[
                                const SizedBox(width: 8),
                                StatePill(
                                  label: '已暂停',
                                  color: scheme.onSurfaceVariant,
                                ),
                              ],
                            ],
                          ),
                          if (asset.provider.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              asset.provider,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  paused
                      ? '已暂停'
                      : asset.cycle == BillingCycle.once
                      ? '—'
                      : money(daily, asset.currency),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: paused ? scheme.onSurfaceVariant : scheme.onSurface,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      priceText,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (showFirstPurchase) ...[
                      const SizedBox(height: 3),
                      Text(
                        '首购 ${money(asset.purchaseAmountMinor, asset.currency)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateLabel(asset.startedOn),
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (asset.startedOn != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        '已用 $days 天',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: 100,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: paused ? '恢复使用' : '暂停服务',
                      onPressed: () =>
                          toggleAssetPause(context, controller, asset),
                      icon: Icon(
                        paused
                            ? Icons.play_circle_outline
                            : Icons.pause_circle_outline,
                        size: 20,
                        color: paused
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    _AssetMenu(controller: controller, asset: asset),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileAssetRow extends StatelessWidget {
  const _MobileAssetRow({required this.controller, required this.asset});

  final AppController controller;
  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paused = asset.status == AssetStatus.paused;
    final today = controller.today;
    final days = BillingEngine.daysUsed(asset, today);
    final daily = BillingEngine.dailyCostMinor(asset);
    final priceText = asset.cycle == BillingCycle.once
        ? '${money(asset.purchaseAmountMinor, asset.currency)} 买断'
        : '${money(asset.renewalAmountMinor, asset.currency)}/${cycleUnit(asset.cycle)}';
    final showFirstPurchase =
        asset.cycle != BillingCycle.once &&
        asset.purchaseAmountMinor != asset.renewalAmountMinor;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showAssetDetail(context, controller, asset),
      child: Opacity(
        opacity: paused ? 0.65 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AssetIconWidget(
                    iconKey: asset.iconKey,
                    name: asset.name,
                    category: asset.category,
                    provider: asset.provider,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                asset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (paused) ...[
                              const SizedBox(width: 8),
                              StatePill(
                                label: '已暂停',
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          asset.provider.isEmpty
                              ? '开通 ${dateLabel(asset.startedOn)} · 已用 $days 天'
                              : '${asset.provider} · 开通 ${dateLabel(asset.startedOn)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _AssetMenu(controller: controller, asset: asset),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          priceText,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (showFirstPurchase) ...[
                          const SizedBox(height: 2),
                          Text(
                            '首购 ${money(asset.purchaseAmountMinor, asset.currency)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        paused
                            ? '已暂停'
                            : asset.cycle == BillingCycle.once
                            ? '一次性'
                            : '${money(daily, asset.currency)}/天',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: paused
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () =>
                        toggleAssetPause(context, controller, asset),
                    icon: Icon(
                      paused
                          ? Icons.play_circle_outline
                          : Icons.pause_circle_outline,
                      size: 16,
                    ),
                    label: Text(
                      paused ? '恢复' : '暂停',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssetMenu extends StatelessWidget {
  const _AssetMenu({required this.controller, required this.asset});

  final AppController controller;
  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final paused = asset.status == AssetStatus.paused;
    return PopupMenuButton<String>(
      tooltip: '更多操作',
      icon: const Icon(Icons.more_horiz, size: 20),
      padding: EdgeInsets.zero,
      onSelected: (action) {
        if (action == 'edit') {
          editAsset(context, controller, asset: asset);
        }
        if (action == 'toggle') {
          toggleAssetPause(context, controller, asset);
        }
        if (action == 'delete') {
          removeAsset(context, controller, asset);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: Text('编辑资产')),
        PopupMenuItem(value: 'toggle', child: Text(paused ? '恢复使用' : '暂停服务')),
        const PopupMenuItem(value: 'delete', child: Text('删除资产')),
      ],
    );
  }
}
