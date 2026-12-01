import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_info.dart';
import '../domain/models.dart';
import '../domain/money.dart';

const appCategories = ['生活', '娱乐', 'AI', '工作', '基础设施', '其他'];
const appCurrencies = ['CNY', 'USD', 'EUR', 'JPY', 'HKD', 'GBP', 'SGD'];

int currencyDigits(String currency) => currencyDecimals(currency);

int? parseMinor(String value, String currency) {
  try {
    final amount = parseAmount(value, currency);
    return amount < 0 ? null : amount;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

String moneyInput(int minor, String currency) {
  final digits = currencyDigits(currency);
  final scale = math.pow(10, digits).toInt();
  if (digits == 0) return minor.toString();
  final absolute = minor.abs();
  return '${minor < 0 ? '-' : ''}${absolute ~/ scale}.${(absolute % scale).toString().padLeft(digits, '0')}';
}

String money(num minor, String currency, {bool approximate = false}) {
  const symbols = {
    'CNY': '¥',
    'USD': '\$',
    'EUR': '€',
    'JPY': 'JP¥',
    'HKD': 'HK\$',
    'GBP': '£',
    'SGD': 'S\$',
  };
  final formatted =
      '${symbols[currency] ?? '$currency '}${formatMoney(minor, currency, includeCurrency: false)}';
  return approximate ? '≈ $formatted' : formatted;
}

String dateLabel(DateTime? value) =>
    value == null ? '未设置' : DateFormat('yyyy-MM-dd').format(value);
String dateTimeLabel(DateTime? value) =>
    value == null ? '尚未同步' : DateFormat('MM-dd HH:mm').format(value.toLocal());
DateTime dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String cycleLabel(BillingCycle cycle) => switch (cycle) {
  BillingCycle.monthly => '月付',
  BillingCycle.quarterly => '三月付',
  BillingCycle.yearly => '年付',
  BillingCycle.once => '一次性',
};

String cycleUnit(BillingCycle cycle) => switch (cycle) {
  BillingCycle.monthly => '月',
  BillingCycle.quarterly => '3个月',
  BillingCycle.yearly => '年',
  BillingCycle.once => '次',
};

String assetStatusLabel(AssetStatus status) => switch (status) {
  AssetStatus.active => '使用中',
  AssetStatus.paused => '已暂停',
};

IconData categoryIcon(String category) {
  if (category == 'AI') return Icons.auto_awesome_outlined;
  if (category == '生活') return Icons.home_outlined;
  if (category == '娱乐') return Icons.movie_outlined;
  if (category == '工作') return Icons.work_outline;
  if (category == '基础设施') return Icons.dns_outlined;
  return Icons.widgets_outlined;
}

Color categoryColor(String category) => switch (category) {
  'AI' => const Color(0xff7867c6),
  '生活' => const Color(0xffb87948),
  '娱乐' => const Color(0xffcb6c8b),
  '工作' => const Color(0xff4a83ba),
  '基础设施' => const Color(0xff218f7b),
  _ => const Color(0xff6c7a89),
};

class PerDayLogo extends StatelessWidget {
  const PerDayLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppInfo.appName,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF26B192), Color(0xFF0F766E)],
        ),
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: CustomPaint(painter: _PerDayLogoPainter()),
    ),
  );
}

class _PerDayLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.068
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final cardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.26, w * 0.56, h * 0.52),
      Radius.circular(w * 0.11),
    );
    canvas.drawRRect(cardRect, stroke);

    // Calendar tabs
    canvas.drawLine(
      Offset(w * 0.36, h * 0.19),
      Offset(w * 0.36, h * 0.29),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.64, h * 0.19),
      Offset(w * 0.64, h * 0.29),
      stroke,
    );

    // Header divider line
    canvas.drawLine(
      Offset(w * 0.23, h * 0.42),
      Offset(w * 0.77, h * 0.42),
      stroke..strokeWidth = w * 0.055,
    );

    // Sunrise dot (per-day sun)
    final sunPaint = Paint()
      ..color = const Color(0xFFFDE68A)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.5, h * 0.56), w * 0.085, sunPaint);

    // Horizon curve
    final horizon = Path()
      ..moveTo(w * 0.33, h * 0.68)
      ..quadraticBezierTo(w * 0.5, h * 0.60, w * 0.67, h * 0.68);
    canvas.drawPath(
      horizon,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.058
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(
        color: Theme.of(context).colorScheme.outlineVariant.withAlpha(110),
      ),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.size = 44});
  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = categoryColor(category);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(categoryIcon(category), color: color, size: size * .5),
    );
  }
}

class StatePill extends StatelessWidget {
  const StatePill({super.key, required this.label, this.color, this.icon});
  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: tint.withAlpha(20),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: tint),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tint,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 5),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 12), trailing!],
    ],
  );
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.caption,
    required this.icon,
    this.emphasized = false,
  });
  final String label, value, caption;
  final IconData icon;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                icon,
                size: 18,
                color: emphasized ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 15),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 29,
                fontWeight: FontWeight.w700,
                letterSpacing: -.8,
                color: emphasized ? scheme.primary : scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.action,
    this.secondaryAction,
  });
  final IconData icon;
  final String title, description;
  final Widget? action, secondaryAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 46, horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(21),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withAlpha(15),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              icon,
              size: 36,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 350),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(
                height: 1.6,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 22), action!],
          if (secondaryAction != null) ...[
            const SizedBox(height: 8),
            secondaryAction!,
          ],
        ],
      ),
    ),
  );
}

class SelectField<T> extends StatelessWidget {
  const SelectField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.helperText,
  });
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? helperText;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: label, helperText: helperText),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        isDense: true,
        items: items,
        onChanged: onChanged,
      ),
    ),
  );
}

class ResponsivePair extends StatelessWidget {
  const ResponsivePair({super.key, required this.first, required this.second});
  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 440) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 18), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 16),
          Expanded(child: second),
        ],
      );
    },
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String description,
  String action = '删除',
  bool destructive = true,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                    )
                  : null,
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}
