import 'dart:convert';

import 'date_utils.dart';

enum ClockRelation { equal, dominates, dominated, concurrent }

ClockRelation compareClocks(Map<String, int> left, Map<String, int> right) {
  var greater = false;
  var smaller = false;
  for (final device in {...left.keys, ...right.keys}) {
    final a = left[device] ?? 0;
    final b = right[device] ?? 0;
    if (a > b) greater = true;
    if (a < b) smaller = true;
  }
  if (greater && smaller) return ClockRelation.concurrent;
  if (greater) return ClockRelation.dominates;
  if (smaller) return ClockRelation.dominated;
  return ClockRelation.equal;
}

Map<String, int> mergeClocks(Iterable<Map<String, int>> clocks) {
  final result = <String, int>{};
  for (final clock in clocks) {
    for (final entry in clock.entries) {
      if (entry.value > (result[entry.key] ?? 0)) {
        result[entry.key] = entry.value;
      }
    }
  }
  return result;
}

Map<String, int> incrementClock(Map<String, int> clock, String deviceId) {
  final result = Map<String, int>.of(clock);
  final next = (result[deviceId] ?? 0) + 1;
  if (next > 9007199254740991) throw StateError('设备版本计数超出精确范围');
  result[deviceId] = next;
  return result;
}

String _text(Object? value, String field) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$field 必须是非空字符串');
  }
  return value;
}

Map<String, dynamic> jsonObject(Object? value, String field) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw FormatException('$field 必须是 JSON 对象');
  }
  return Map<String, dynamic>.from(value);
}

dynamic _freezeJson(dynamic value) {
  if (value == null || value is String || value is bool || value is int) {
    return value;
  }
  if (value is double && value.isFinite) return value;
  if (value is List) return List<dynamic>.unmodifiable(value.map(_freezeJson));
  if (value is Map && value.keys.every((key) => key is String)) {
    return Map<String, dynamic>.unmodifiable(
      value.map((key, item) => MapEntry(key as String, _freezeJson(item))),
    );
  }
  throw const FormatException('记录包含不能序列化的 JSON 值');
}

dynamic _canonicalValue(dynamic value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _canonicalValue(value[key])};
  }
  if (value is List) return value.map(_canonicalValue).toList();
  return value;
}

/// Stable equality and serialization independent of map insertion order.
String canonicalJson(Object? value) => jsonEncode(_canonicalValue(value));

class RecordEnvelope {
  RecordEnvelope({
    required String id,
    required String type,
    required Map<String, dynamic> data,
    required Map<String, int> clock,
    required DateTime updatedAt,
    required String updatedBy,
    this.deleted = false,
  }) : id = _text(id, 'id'),
       type = _text(type, 'type'),
       data = _freezeJson(data) as Map<String, dynamic>,
       clock = Map<String, int>.unmodifiable(_validateClock(clock)),
       updatedAt = updatedAt.toUtc(),
       updatedBy = _text(updatedBy, 'updatedBy');

  final String id;
  final String type;
  final Map<String, dynamic> data;
  final Map<String, int> clock;
  final DateTime updatedAt;
  final String updatedBy;
  final bool deleted;

  static Map<String, int> _validateClock(Map<String, int> value) {
    for (final entry in value.entries) {
      if (entry.key.trim().isEmpty ||
          entry.value < 0 ||
          entry.value > 9007199254740991) {
        throw const FormatException('版本向量必须包含非负精确整数和有效设备ID');
      }
    }
    return value;
  }

  RecordEnvelope copyWith({
    String? id,
    String? type,
    Map<String, dynamic>? data,
    Map<String, int>? clock,
    DateTime? updatedAt,
    String? updatedBy,
    bool? deleted,
  }) => RecordEnvelope(
    id: id ?? this.id,
    type: type ?? this.type,
    data: data ?? this.data,
    clock: clock ?? this.clock,
    updatedAt: updatedAt ?? this.updatedAt,
    updatedBy: updatedBy ?? this.updatedBy,
    deleted: deleted ?? this.deleted,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'data': jsonDecode(canonicalJson(data)),
    'clock': Map<String, int>.of(clock),
    'updatedAt': updatedAt.toIso8601String(),
    'updatedBy': updatedBy,
    'deleted': deleted,
  };

  factory RecordEnvelope.fromJson(Map<String, dynamic> json) {
    final rawClock = jsonObject(json['clock'], 'clock');
    final clock = <String, int>{};
    for (final entry in rawClock.entries) {
      if (entry.value is! int) throw const FormatException('版本计数必须是整数');
      clock[entry.key] = entry.value as int;
    }
    final timestamp = json['updatedAt'];
    if (timestamp is! String) {
      throw const FormatException('updatedAt 必须是带时区的 ISO 时间');
    }
    final parts = RegExp(
      r'^\d{4}-\d{2}-\d{2}T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$',
    ).firstMatch(timestamp);
    if (parts == null ||
        int.parse(parts[1]!) > 23 ||
        int.parse(parts[2]!) > 59 ||
        int.parse(parts[3]!) > 59) {
      throw const FormatException('updatedAt 必须是有效的带时区 ISO 时间');
    }
    parseDate(timestamp.substring(0, 10), 'updatedAt');
    final zone = parts[4]!;
    if (zone != 'Z' &&
        (int.parse(zone.substring(1, 3)) > 23 ||
            int.parse(zone.substring(4)) > 59)) {
      throw const FormatException('updatedAt 时区无效');
    }
    final deleted = json['deleted'] ?? false;
    if (deleted is! bool) throw const FormatException('deleted 必须是布尔值');
    return RecordEnvelope(
      id: _text(json['id'], 'id'),
      type: _text(json['type'], 'type'),
      data: jsonObject(json['data'], 'data'),
      clock: clock,
      updatedAt: DateTime.parse(timestamp),
      updatedBy: _text(json['updatedBy'], 'updatedBy'),
      deleted: deleted,
    );
  }
}

class SyncChange {
  SyncChange({required String changeId, required this.record})
    : changeId = _text(changeId, 'changeId');

  final String changeId;
  final RecordEnvelope record;

  Map<String, dynamic> toJson() => {
    'changeId': changeId,
    'record': record.toJson(),
  };

  factory SyncChange.fromJson(Map<String, dynamic> json) => SyncChange(
    changeId: _text(json['changeId'], 'changeId'),
    record: RecordEnvelope.fromJson(jsonObject(json['record'], 'record')),
  );
}

class SyncConflict {
  SyncConflict({required String id, required this.local, required this.remote})
    : id = _text(id, 'id') {
    if (local.id != remote.id) throw const FormatException('冲突双方的记录ID必须一致');
    if (local.type != remote.type) throw const FormatException('冲突双方的记录类型必须一致');
  }

  final String id;
  final RecordEnvelope local;
  final RecordEnvelope remote;

  Map<String, dynamic> toJson() => {
    'id': id,
    'local': local.toJson(),
    'remote': remote.toJson(),
  };

  factory SyncConflict.fromJson(Map<String, dynamic> json) => SyncConflict(
    id: _text(json['id'], 'id'),
    local: RecordEnvelope.fromJson(jsonObject(json['local'], 'local')),
    remote: RecordEnvelope.fromJson(jsonObject(json['remote'], 'remote')),
  );
}
