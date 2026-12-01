import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'widgets.dart';

class EditorFrame extends StatelessWidget {
  const EditorFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.formKey,
    required this.child,
    required this.onSave,
    this.saveLabel = '保存',
    this.icon = Icons.edit_outlined,
  });
  final String title, subtitle, saveLabel;
  final GlobalKey<FormState> formKey;
  final Widget child;
  final VoidCallback onSave;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = math.min(
      740.0,
      math.max(220.0, media.size.height - media.viewInsets.bottom - 56),
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 580,
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 14, 18),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withAlpha(18),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      icon,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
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
                child: Form(key: formKey, child: child),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(onPressed: onSave, child: Text(saveLabel)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.clearable = false,
    this.lastDate,
    this.helperText,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool clearable;
  final DateTime? lastDate;
  final String? helperText;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () async {
      final last = lastDate ?? DateTime(DateTime.now().year + 50, 12, 31);
      var initial = value ?? dayOnly(DateTime.now());
      if (initial.isAfter(last)) initial = last;
      if (initial.isBefore(DateTime(1970))) initial = DateTime(1970);
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(1970),
        lastDate: last,
        helpText: label,
        cancelText: '取消',
        confirmText: '确定',
      );
      if (picked != null) onChanged(picked);
    },
    child: InputDecorator(
      decoration: InputDecoration(labelText: label, helperText: helperText),
      child: Row(
        children: [
          Expanded(
            child: Text(
              dateLabel(value),
              style: value == null
                  ? TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )
                  : null,
            ),
          ),
          if (clearable && value != null)
            SizedBox(
              width: 28,
              height: 24,
              child: IconButton(
                padding: EdgeInsets.zero,
                iconSize: 17,
                tooltip: '清除$label',
                onPressed: () => onChanged(null),
                icon: const Icon(Icons.close),
              ),
            )
          else
            Icon(
              Icons.calendar_today_outlined,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
        ],
      ),
    ),
  );
}

class CategoryField extends StatelessWidget {
  const CategoryField({super.key, required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextFormField(
        controller: controller,
        decoration: const InputDecoration(
          labelText: '分类',
          hintText: '例如：生活、AI、基础设施',
        ),
        maxLength: 40,
        validator: (value) =>
            value == null || value.trim().isEmpty ? '请输入分类' : null,
      ),
      Wrap(
        spacing: 6,
        runSpacing: 5,
        children: appCategories
            .map(
              (category) => ActionChip(
                label: Text(category, style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                onPressed: () => controller.text = category,
              ),
            )
            .toList(),
      ),
    ],
  );
}

String? requiredName(String? value) =>
    value == null || value.trim().isEmpty ? '请输入名称' : null;
String? amountValidation(String? value, String currency) {
  if (value == null || value.trim().isEmpty) return '请输入金额';
  if (parseMinor(value, currency) == null) {
    final digits = currencyDigits(currency);
    return digits == 0 ? '$currency 请填写非负整数' : '请填写非负金额，最多 $digits 位小数';
  }
  return null;
}
