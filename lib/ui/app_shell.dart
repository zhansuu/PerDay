import 'package:flutter/material.dart';

import '../app_controller.dart';
import 'actions.dart';
import 'assets_page.dart';
import 'settings_page.dart';
import 'widgets.dart';

class AssetDeskShell extends StatefulWidget {
  const AssetDeskShell({super.key, required this.controller});
  final AppController controller;

  @override
  State<AssetDeskShell> createState() => _AssetDeskShellState();
}

class _AssetDeskShellState extends State<AssetDeskShell> {
  int _page = 0;
  static const _titles = ['我的资产', '设置'];
  static const _descriptions = [
    '管理数字资产与周期订阅，实时查看每日与每月平均成本',
    '连接你自己的 WebDAV，管理数据备份与续费提醒',
  ];
  static const _icons = [Icons.layers_outlined, Icons.tune];
  static const _selectedIcons = [Icons.layers, Icons.tune];

  void _go(int page) => setState(() => _page = page);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      return LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 820;
          final padding = desktop ? 28.0 : 16.0;
          final pages = <Widget>[
            AssetsPage(controller: controller),
            SettingsPage(controller: controller),
          ];
          final content = Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  desktop ? 28 : 18,
                  padding,
                  18,
                ),
                child: _header(context, desktop),
              ),
              if (controller.error != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(padding, 0, padding, 16),
                  child: _ErrorBanner(controller: controller),
                ),
              if (controller.conflicts.isNotEmpty && _page != 1)
                Padding(
                  padding: EdgeInsets.fromLTRB(padding, 0, padding, 16),
                  child: _ConflictBanner(
                    count: controller.conflicts.length,
                    onTap: () => _go(1),
                  ),
                ),
              Expanded(
                child: controller.loading
                    ? const Center(child: CircularProgressIndicator())
                    : IndexedStack(
                        index: _page,
                        children: [
                          for (var index = 0; index < pages.length; index++)
                            SingleChildScrollView(
                              key: PageStorageKey('assetdesk-page-$index'),
                              padding: EdgeInsets.fromLTRB(
                                padding,
                                0,
                                padding,
                                28,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1120,
                                  ),
                                  child: pages[index],
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );

          return Scaffold(
            appBar: desktop
                ? null
                : AppBar(
                    title: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PerDayLogo(size: 30),
                        SizedBox(width: 10),
                        Text(
                          'PerDay',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      IconButton(
                        tooltip: '立即同步',
                        onPressed: controller.isSyncing || controller.loading
                            ? null
                            : () => runUiAction(
                                context,
                                controller,
                                controller.synchronize,
                              ),
                        icon: controller.isSyncing
                            ? const SizedBox(
                                width: 19,
                                height: 19,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync),
                      ),
                      const SizedBox(width: 5),
                    ],
                  ),
            bottomNavigationBar: desktop
                ? null
                : NavigationBar(
                    selectedIndex: _page,
                    onDestinationSelected: _go,
                    height: 68,
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    destinations: List.generate(
                      _titles.length,
                      (index) => NavigationDestination(
                        icon: Icon(_icons[index], size: 22),
                        selectedIcon: Icon(_selectedIcons[index], size: 22),
                        label: ['资产', '设置'][index],
                      ),
                    ),
                  ),
            body: SafeArea(
              top: desktop,
              child: Row(
                children: [
                  if (desktop)
                    _DesktopSidebar(
                      controller: controller,
                      selected: _page,
                      onSelected: _go,
                    ),
                  Expanded(child: content),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  Widget _header(BuildContext context, bool desktop) {
    final controller = widget.controller;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _titles[_page],
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                    ),
                  ),
                  if (desktop) ...[
                    const SizedBox(height: 6),
                    Text(
                      _descriptions[_page],
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (desktop) ...[
              OutlinedButton.icon(
                onPressed: controller.isSyncing || controller.loading
                    ? null
                    : () => runUiAction(
                        context,
                        controller,
                        controller.synchronize,
                      ),
                icon: controller.isSyncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 18),
                label: Text(controller.isSyncing ? '同步中' : '同步'),
              ),
              if (_page == 0) const SizedBox(width: 12),
            ],
            if (_page == 0)
              FilledButton.icon(
                onPressed: controller.loading
                    ? null
                    : () => editAsset(context, controller),
                icon: const Icon(Icons.add, size: 18),
                label: Text(desktop ? '新增资产' : '新增'),
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.controller,
    required this.selected,
    required this.onSelected,
  });
  final AppController controller;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const labels = ['我的资产', '设置'];
    const icons = [Icons.layers_outlined, Icons.tune];
    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          right: BorderSide(color: scheme.outlineVariant.withAlpha(110)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 26, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Row(
                children: [
                  const PerDayLogo(size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PerDay',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '每日成本 · 资产台',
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
                ],
              ),
            ),
            const SizedBox(height: 36),
            for (var index = 0; index < labels.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Material(
                  color: selected == index
                      ? scheme.primary.withAlpha(21)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () => onSelected(index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 15,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            icons[index],
                            size: 21,
                            color: selected == index
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Text(
                              labels[index],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: selected == index
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected == index
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (index == 1 && controller.conflicts.isNotEmpty)
                            StatePill(
                              label: '${controller.conflicts.length}',
                              color: scheme.error,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: scheme.primary.withAlpha(13),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: scheme.primary,
                        size: 17,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '数据保存在本机',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    '同步到你自己的 WebDAV',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 19),
            InkWell(
              onTap: () => onSelected(1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      controller.isSyncing ? Icons.sync : Icons.cloud_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        controller.isSyncing
                            ? '正在同步…'
                            : controller.syncSettings == null
                            ? '尚未设置同步'
                            : '上次 ${dateTimeLabel(controller.lastSyncAt)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 9, 5, 9),
          decoration: BoxDecoration(
            color: scheme.error.withAlpha(15),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 19, color: scheme.error),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  controller.error ?? '',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: scheme.error,
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭提示',
                onPressed: controller.clearError,
                icon: Icon(Icons.close, size: 17, color: scheme.error),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConflictBanner extends StatelessWidget {
  const _ConflictBanner({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1120),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withAlpha(15),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            Icon(
              Icons.merge_type,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '有 $count 条同步冲突需要选择版本',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            TextButton(onPressed: onTap, child: const Text('查看')),
          ],
        ),
      ),
    ),
  );
}
