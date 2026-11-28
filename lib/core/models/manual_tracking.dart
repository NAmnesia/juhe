/// 独立「单号查件」数据模型 - 纯 Dart
///
/// 与电商账号自动同步的包裹列表彻底分离，独立持久化，互不干扰。
library;

import 'dart:convert';

import '../parser/trace_time.dart';
import 'identity_code.dart';
import 'package.dart';
import 'package_status.dart';

class ManualTrackingItem {
  final String id;
  final String trackingNumber;
  final CourierType courier;
  final bool courierManuallySet;
  final String remark;
  final String pickupCode;
  final String stationName;
  final String location;
  final PackageStatus status;
  final String latestDescription;
  final String? rawTimelineJson;
  final IdentityCodeType? boundIdentityCode;
  final bool identityCodeManuallySet;
  final String sourceHint; // 如：菜鸟接口 / 本地短信补全 / 手动录入 / 公开查询
  final DateTime addedAt;
  final DateTime? lastUpdatedAt;
  final DateTime? pickedUpAt;

  const ManualTrackingItem({
    required this.id,
    required this.trackingNumber,
    required this.courier,
    this.courierManuallySet = false,
    this.remark = '',
    this.pickupCode = '',
    this.stationName = '',
    this.location = '',
    this.status = PackageStatus.transit,
    this.latestDescription = '',
    this.rawTimelineJson,
    this.boundIdentityCode,
    this.identityCodeManuallySet = false,
    this.sourceHint = '手动添加',
    required this.addedAt,
    this.lastUpdatedAt,
    this.pickedUpAt,
  });

  CourierType get effectiveCourier {
    if (courier != CourierType.other) return courier;
    return courierFromTrackingNumber(trackingNumber);
  }

  String get displayTitle {
    if (remark.trim().isNotEmpty) return remark.trim();
    return '${effectiveCourier.displayName}包裹';
  }

  bool get isCompleted =>
      status == PackageStatus.pickedUp || status == PackageStatus.archived;

  /// 将历史遗留的 `{time, desc, status}` 节点规范为标准 `{tag, time, text}` 协议格式
  static String? normalizeTimelineJson(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return rawJson;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return rawJson;
      var changed = false;
      final normalized = <Map<String, String>>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final rawText = (item['text'] ?? item['desc'] ?? item['context'] ?? '')
            .toString()
            .trim();
        final rawTag = (item['tag'] ?? item['status'] ?? '').toString().trim();
        final rawTime = (item['time'] ?? '').toString().trim();
        if (rawText.isEmpty && rawTag.isEmpty) continue;
        final normTime = normalizeTraceTime(rawTime) ?? rawTime;
        if (item['text'] == null ||
            normTime != rawTime ||
            (rawTag.isNotEmpty && item['tag'] == null)) {
          changed = true;
        }
        normalized.add({
          'tag': rawTag,
          'time': normTime,
          'text': rawText,
        });
      }
      if (!changed) return rawJson;
      return normalized.isEmpty ? null : jsonEncode(normalized);
    } catch (_) {
      return rawJson;
    }
  }

  /// 解析后的时间轴节点（与 Package.parsedTimeline 保持一致格式）
  List<Map<String, String>> get parsedTimeline {
    final normalizedJson = normalizeTimelineJson(rawTimelineJson);
    if (normalizedJson == null || normalizedJson.isEmpty) return const [];
    try {
      final decoded = jsonDecode(normalizedJson);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            {
              for (final e in item.entries)
                if (e.key != null && e.value != null)
                  e.key.toString(): e.value.toString(),
            },
      ];
    } catch (_) {
      return const [];
    }
  }

  /// 转为轻量 Package 视图以便复用物流时间轴弹窗
  Package toTimelinePackage() {
    return Package(
      id: 'TRK_$id',
      trackingNumber: trackingNumber,
      courier: effectiveCourier,
      pickupCode: pickupCode,
      location: location,
      stationName: stationName.isNotEmpty ? stationName : null,
      description: latestDescription,
      urgency: status.isArrived ? UrgencyLevel.urgent : UrgencyLevel.normal,
      status: status,
      addedAt: addedAt,
      lastFetchedAt: lastUpdatedAt,
      pickedUpAt: pickedUpAt,
      goodsName: displayTitle,
      platform: 'manual',
      rawTimelineJson: normalizeTimelineJson(rawTimelineJson),
    );
  }

  ManualTrackingItem copyWith({
    String? id,
    String? trackingNumber,
    CourierType? courier,
    bool? courierManuallySet,
    String? remark,
    String? pickupCode,
    String? stationName,
    String? location,
    PackageStatus? status,
    String? latestDescription,
    String? rawTimelineJson,
    IdentityCodeType? boundIdentityCode,
    bool clearBoundIdentityCode = false,
    bool? identityCodeManuallySet,
    String? sourceHint,
    DateTime? addedAt,
    DateTime? lastUpdatedAt,
    DateTime? pickedUpAt,
    bool clearPickedUpAt = false,
  }) {
    return ManualTrackingItem(
      id: id ?? this.id,
      trackingNumber: trackingNumber ?? this.trackingNumber,
      courier: courier ?? this.courier,
      courierManuallySet: courierManuallySet ?? this.courierManuallySet,
      remark: remark ?? this.remark,
      pickupCode: pickupCode ?? this.pickupCode,
      stationName: stationName ?? this.stationName,
      location: location ?? this.location,
      status: status ?? this.status,
      latestDescription: latestDescription ?? this.latestDescription,
      rawTimelineJson: rawTimelineJson ?? this.rawTimelineJson,
      boundIdentityCode: clearBoundIdentityCode
          ? null
          : (boundIdentityCode ?? this.boundIdentityCode),
      identityCodeManuallySet:
          identityCodeManuallySet ?? this.identityCodeManuallySet,
      sourceHint: sourceHint ?? this.sourceHint,
      addedAt: addedAt ?? this.addedAt,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      pickedUpAt: clearPickedUpAt ? null : (pickedUpAt ?? this.pickedUpAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'trackingNumber': trackingNumber,
        'courier': courier.name,
        'courierManuallySet': courierManuallySet,
        'remark': remark,
        'pickupCode': pickupCode,
        'stationName': stationName,
        'location': location,
        'status': status.name,
        'latestDescription': latestDescription,
        'rawTimelineJson': rawTimelineJson,
        'boundIdentityCode': boundIdentityCode?.name,
        'identityCodeManuallySet': identityCodeManuallySet,
        'sourceHint': sourceHint,
        'addedAt': addedAt.toIso8601String(),
        'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
        'pickedUpAt': pickedUpAt?.toIso8601String(),
      };

  factory ManualTrackingItem.fromJson(Map<dynamic, dynamic> json) {
    final courierName = (json['courier'] ?? 'other').toString();
    final courier = CourierType.values.firstWhere(
      (c) => c.name == courierName,
      orElse: () => CourierType.other,
    );
    final statusName = (json['status'] ?? 'transit').toString();
    final status = PackageStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => PackageStatus.transit,
    );
    return ManualTrackingItem(
      id: (json['id'] ?? '').toString(),
      trackingNumber: (json['trackingNumber'] ?? '').toString(),
      courier: courier,
      courierManuallySet: json['courierManuallySet'] == true,
      remark: (json['remark'] ?? '').toString(),
      pickupCode: (json['pickupCode'] ?? '').toString(),
      stationName: (json['stationName'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      status: status,
      latestDescription: (json['latestDescription'] ?? '').toString(),
      rawTimelineJson: normalizeTimelineJson(json['rawTimelineJson']?.toString()),
      boundIdentityCode:
          IdentityCodeTypeX.fromKey(json['boundIdentityCode']?.toString()),
      identityCodeManuallySet: json['identityCodeManuallySet'] == true,
      sourceHint: (json['sourceHint'] ?? '手动添加').toString(),
      addedAt: DateTime.tryParse((json['addedAt'] ?? '').toString()) ??
          DateTime.now(),
      lastUpdatedAt: DateTime.tryParse((json['lastUpdatedAt'] ?? '').toString()),
      pickedUpAt: DateTime.tryParse((json['pickedUpAt'] ?? '').toString()),
    );
  }
}
