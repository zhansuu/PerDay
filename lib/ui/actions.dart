import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../domain/models.dart';
import 'asset_editor.dart';
import 'widgets.dart';

Future<void> runUiAction(
  BuildContext context,
  AppController controller,
  Future<void> Function() action,
) async {
  FocusManager.instance.primaryFocus?.unfocus();
  controller.clearError();
  try {
    await action();
    if (!context.mounted) return;
    final message = controller.error ?? controller.statusMessage;
    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
    }
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('操作未完成，请稍后重试。'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

Future<void> editAsset(
  BuildContext context,
  AppController controller, {
  Asset? asset,
}) async {
  final result = await showAssetEditor(
    context,
    initial: asset,
    today: controller.today,
  );
  if (result != null && context.mounted) {
    await runUiAction(context, controller, () => controller.saveAsset(result));
  }
}

Future<void> toggleAssetPause(
  BuildContext context,
  AppController controller,
  Asset asset,
) =>
    runUiAction(context, controller, () => controller.toggleAssetStatus(asset));

Future<void> removeAsset(
  BuildContext context,
  AppController controller,
  Asset asset,
) async {
  final confirmed = await confirmAction(
    context,
    title: '删除「${asset.name}」？',
    description: '删除会同步到其它设备。',
  );
  if (confirmed && context.mounted) {
    await runUiAction(
      context,
      controller,
      () => controller.deleteAsset(asset.id),
    );
  }
}
