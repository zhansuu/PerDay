import 'date_utils.dart';
import 'money.dart';

enum BillingCycle { monthly, quarterly, yearly, once }

enum AssetStatus { active, paused }

const Object _unset = Object();

String _string(Map<String, dynamic> json, String key, {String? fallback}) {
  final value = json[key];
  if (value == null && fallback != null) return fallback;
  if (value is! String) throw FormatException('$key 必须是字符串');
  return value;
}

String _requiredText(String value, String field) {
  if (value.trim().isEmpty) throw ArgumentError.value(value, field, '不能为空');
  return value;
}

int _integer(Map<String, dynamic> json, String key, {int? fallback}) {
  final value = json[key];
  if (value == null && fallback != null) return fallback;
  if (value is! int) throw FormatException('$key 必须是整数');
  return value;
}

T _enum<T extends Enum>(
  List<T> values,
  Object? value,
  T fallback,
  String field,
) {
  if (value == null) return fallback;
  if (value is! String) throw FormatException('$field 必须是字符串');
  for (final item in values) {
    if (item.name == value) return item;
  }
  throw FormatException('$field 的值无效');
}

String _currency(String value) {
  final code = value.trim().toUpperCase();
  currencyDecimals(code);
  return code;
}

int _amount(int value, String field) {
  if (value < 0 || value > maxExactMinorAmount) {
    throw ArgumentError.value(value, field, '金额必须在精确存储范围内且不能为负');
  }
  return value;
}

class Asset {
  Asset({
    required String id,
    required String name,
    this.category = '其他',
    this.iconKey = '',
    this.provider = '',
    DateTime? startedOn,
    this.cycle = BillingCycle.monthly,
    int purchaseAmountMinor = 0,
    int renewalAmountMinor = 0,
    String currency = 'CNY',
    this.status = AssetStatus.active,
    DateTime? pausedOn,
    this.managementUrl = '',
    this.reminderDays = 3,
    this.notes = '',
    List<String> tags = const [],
  }) : id = _requiredText(id, 'id'),
       name = _requiredText(name, 'name'),
       startedOn = startedOn == null ? null : dateOnly(startedOn),
       purchaseAmountMinor = _amount(
         purchaseAmountMinor,
         'purchaseAmountMinor',
       ),
       renewalAmountMinor = _amount(renewalAmountMinor, 'renewalAmountMinor'),
       currency = _currency(currency),
       pausedOn = pausedOn == null ? null : dateOnly(pausedOn),
       tags = List<String>.unmodifiable(tags) {
    if (reminderDays < 0) {
      throw ArgumentError.value(reminderDays, 'reminderDays', '提醒天数不能为负');
    }
  }

  final String id;
  final String name;
  final String category;
  final String iconKey;
  final String provider;
  final DateTime? startedOn;
  final BillingCycle cycle;
  final int purchaseAmountMinor;
  final int renewalAmountMinor;
  final String currency;
  final AssetStatus status;
  final DateTime? pausedOn;
  final String managementUrl;
  final int reminderDays;
  final String notes;
  final List<String> tags;

  Asset copyWith({
    String? id,
    String? name,
    String? category,
    String? iconKey,
    String? provider,
    Object? startedOn = _unset,
    BillingCycle? cycle,
    int? purchaseAmountMinor,
    int? renewalAmountMinor,
    String? currency,
    AssetStatus? status,
    Object? pausedOn = _unset,
    String? managementUrl,
    int? reminderDays,
    String? notes,
    List<String>? tags,
  }) => Asset(
    id: id ?? this.id,
    name: name ?? this.name,
    category: category ?? this.category,
    iconKey: iconKey ?? this.iconKey,
    provider: provider ?? this.provider,
    startedOn: identical(startedOn, _unset)
        ? this.startedOn
        : startedOn as DateTime?,
    cycle: cycle ?? this.cycle,
    purchaseAmountMinor: purchaseAmountMinor ?? this.purchaseAmountMinor,
    renewalAmountMinor: renewalAmountMinor ?? this.renewalAmountMinor,
    currency: currency ?? this.currency,
    status: status ?? this.status,
    pausedOn: identical(pausedOn, _unset)
        ? this.pausedOn
        : pausedOn as DateTime?,
    managementUrl: managementUrl ?? this.managementUrl,
    reminderDays: reminderDays ?? this.reminderDays,
    notes: notes ?? this.notes,
    tags: tags ?? this.tags,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'iconKey': iconKey,
    'provider': provider,
    'startedOn': startedOn == null ? null : dateKey(startedOn!),
    'cycle': cycle.name,
    'purchaseAmountMinor': purchaseAmountMinor,
    'renewalAmountMinor': renewalAmountMinor,
    'currency': currency,
    'status': status.name,
    'pausedOn': pausedOn == null ? null : dateKey(pausedOn!),
    'managementUrl': managementUrl,
    'reminderDays': reminderDays,
    'notes': notes,
    'tags': tags.toList(),
  };

  factory Asset.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'] ?? <String>[];
    if (rawTags is! List || rawTags.any((item) => item is! String)) {
      throw const FormatException('tags 必须是字符串列表');
    }
    final rawStatus = json['status'];
    final mappedStatus = rawStatus == 'archived'
        ? AssetStatus.paused
        : _enum(AssetStatus.values, rawStatus, AssetStatus.active, 'status');
    return Asset(
      id: _string(json, 'id'),
      name: _string(json, 'name'),
      category: _string(json, 'category', fallback: '其他'),
      iconKey: _string(json, 'iconKey', fallback: ''),
      provider: _string(json, 'provider', fallback: ''),
      startedOn: parseOptionalDate(json['startedOn'], 'startedOn'),
      cycle: _enum(
        BillingCycle.values,
        json['cycle'],
        BillingCycle.monthly,
        'cycle',
      ),
      purchaseAmountMinor: _integer(json, 'purchaseAmountMinor', fallback: 0),
      renewalAmountMinor: _integer(json, 'renewalAmountMinor', fallback: 0),
      currency: _string(json, 'currency', fallback: 'CNY'),
      status: mappedStatus,
      pausedOn: parseOptionalDate(json['pausedOn'], 'pausedOn'),
      managementUrl: _string(json, 'managementUrl', fallback: ''),
      reminderDays: _integer(json, 'reminderDays', fallback: 3),
      notes: _string(json, 'notes', fallback: ''),
      tags: rawTags.cast<String>(),
    );
  }
}
