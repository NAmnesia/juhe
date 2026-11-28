/// 独立「单号查件」状态管理（与电商同步包裹隔离）
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/identity_code.dart';
import '../../core/models/manual_tracking.dart';
import '../../core/models/package.dart';
import '../../core/models/package_status.dart';
import '../../core/parser/local_pickup_parser.dart';
import '../../platform/services/waybill_query_service.dart';
import '../../platform/storage/manual_tracking_store.dart';
import 'local_capture_provider.dart';
import 'package_provider.dart';

class ManualTrackingNotifier extends StateNotifier<List<ManualTrackingItem>> {
  final Ref _ref;
  final ManualTrackingStore _store;
  final WaybillQueryService _queryService;
  final Set<String> _refreshingIds = {};

  ManualTrackingNotifier(
    this._ref, {
    ManualTrackingStore? store,
    WaybillQueryService? queryService,
  })  : _store = store ?? ManualTrackingStore(),
        _queryService = queryService ?? WaybillQueryService(),
        super((store ?? ManualTrackingStore()).readAll());

  bool isRefreshing(String id) => _refreshingIds.contains(id);

  Future<ManualTrackingItem> addTracking({
    required String trackingNumber,
    String remark = '',
    CourierType? courierOverride,
    String manualPickupCode = '',
    String manualStationName = '',
    IdentityCodeType? manualIdentityCode,
  }) async {
    final normalizedTn = trackingNumber
        .replaceAll(RegExp(r'\s+'), '')
        .trim()
        .toUpperCase();
    final existingIdx = state.indexWhere(
      (e) => e.trackingNumber.toUpperCase() == normalizedTn,
    );

    final courier = courierOverride ?? courierFromTrackingNumber(normalizedTn);
    final now = DateTime.now();

    ManualTrackingItem item;
    if (existingIdx != -1) {
      final prev = state[existingIdx];
      item = prev.copyWith(
        remark: remark.trim().isNotEmpty ? remark.trim() : prev.remark,
        courier: courierOverride ??
            (prev.courierManuallySet
                ? prev.courier
                : (courier != CourierType.other ? courier : prev.courier)),
        courierManuallySet:
            courierOverride != null ? true : prev.courierManuallySet,
        pickupCode: manualPickupCode.trim().isNotEmpty
            ? manualPickupCode.trim()
            : prev.pickupCode,
        stationName: manualStationName.trim().isNotEmpty
            ? manualStationName.trim()
            : prev.stationName,
        boundIdentityCode: manualIdentityCode ?? prev.boundIdentityCode,
        identityCodeManuallySet:
            manualIdentityCode != null ? true : prev.identityCodeManuallySet,
      );
    } else {
      final inferred = manualIdentityCode ??
          inferIdentityCodeType(stationName: manualStationName);
      item = ManualTrackingItem(
        id: 'M_${now.millisecondsSinceEpoch}_${normalizedTn.hashCode.abs() % 10000}',
        trackingNumber: normalizedTn,
        courier: courier,
        courierManuallySet: courierOverride != null,
        remark: remark.trim(),
        pickupCode: manualPickupCode.trim(),
        stationName: manualStationName.trim(),
        location: manualStationName.trim(),
        status: manualPickupCode.trim().isNotEmpty
            ? PackageStatus.arrived
            : PackageStatus.transit,
        boundIdentityCode: inferred,
        identityCodeManuallySet: manualIdentityCode != null,
        sourceHint: manualPickupCode.trim().isNotEmpty ? '手动录入' : '查询中...',
        addedAt: now,
      );
    }

    await _upsert(item);
    return refreshItem(item.id);
  }

  Future<ManualTrackingItem> refreshItem(String id) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) {
      throw StateError('Tracking item not found: $id');
    }
    final current = state[idx];
    _refreshingIds.add(id);
    // 触发 UI 刷新态
    state = [...state];

    try {
      final localRecords = _ref.read(localCaptureProvider).records;
      final syncedPackages = _ref.read(packageListProvider);
      final result = await _queryService.query(
        trackingNumber: current.trackingNumber,
        initialCourier: current.effectiveCourier,
        courierLockedByUser: current.courierManuallySet,
        localRecords: localRecords,
        syncedPackages: syncedPackages,
      );
      final latestIdx = state.indexWhere((e) => e.id == id);
      if (latestIdx == -1) return current;
      final updated = WaybillQueryService.applyQueryResult(
        state[latestIdx],
        result,
      );
      await _upsert(updated);
      return updated;
    } finally {
      _refreshingIds.remove(id);
      if (mounted) state = [...state];
    }
  }

  /// 手动切换/纠偏单号卡片的快递公司并立即重查（传 null 恢复自动识别）
  Future<ManualTrackingItem> setCourierAndRefresh(
    String id,
    CourierType? courier,
  ) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) {
      throw StateError('Tracking item not found: $id');
    }
    final cur = state[idx];
    final nextCourier =
        courier ?? courierFromTrackingNumber(cur.trackingNumber);
    final updated = cur.copyWith(
      courier: nextCourier,
      courierManuallySet: courier != null,
      sourceHint: '切换承运商重查中...',
    );
    await _upsert(updated);
    return refreshItem(id);
  }

  Future<void> refreshAllActive() async {
    final activeIds = [
      for (final item in state)
        if (!item.isCompleted) item.id,
    ];
    for (final id in activeIds) {
      try {
        await refreshItem(id);
      } catch (_) {}
    }
  }

  /// 更新手工取件码 / 备注 / 驿站名
  Future<void> updateManualFields(
    String id, {
    String? remark,
    String? pickupCode,
    String? stationName,
  }) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final cur = state[idx];
    final nextCode = pickupCode != null ? pickupCode.trim() : cur.pickupCode;
    final nextStation =
        stationName != null ? stationName.trim() : cur.stationName;
    final inferred = cur.identityCodeManuallySet
        ? cur.boundIdentityCode
        : (inferIdentityCodeType(
                stationName: nextStation, description: cur.latestDescription) ??
            cur.boundIdentityCode);

    final updated = cur.copyWith(
      remark: remark != null ? remark.trim() : cur.remark,
      pickupCode: nextCode,
      stationName: nextStation,
      location: nextStation.isNotEmpty ? nextStation : cur.location,
      status: nextCode.isNotEmpty && !cur.isCompleted
          ? PackageStatus.arrived
          : cur.status,
      boundIdentityCode: inferred,
      sourceHint: pickupCode != null && pickupCode.trim().isNotEmpty
          ? '手动补码'
          : cur.sourceHint,
      lastUpdatedAt: DateTime.now(),
    );
    await _upsert(updated);
  }

  /// 粘贴取件短信一键解析并回填到该单号卡片
  Future<ParsedPickupRecord?> backfillFromSmsText(
    String id,
    String rawText,
  ) async {
    final rules = _ref.read(localCaptureProvider).customRules;
    final parsed = LocalPickupParser.parse(
      rawText,
      channel: CaptureSourceChannel.manualPaste,
      customRules: rules,
    );
    if (parsed == null) return null;

    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) return null;
    final cur = state[idx];
    final nextIdCode = cur.identityCodeManuallySet
        ? cur.boundIdentityCode
        : (parsed.identityCodeType ?? cur.boundIdentityCode);
    final updated = cur.copyWith(
      pickupCode: parsed.pickupCode,
      stationName:
          parsed.stationName.isNotEmpty ? parsed.stationName : cur.stationName,
      location:
          parsed.stationName.isNotEmpty ? parsed.stationName : cur.location,
      courier:
          parsed.courier != CourierType.other ? parsed.courier : cur.courier,
      status: cur.isCompleted ? cur.status : PackageStatus.arrived,
      latestDescription: parsed.snippet,
      boundIdentityCode: nextIdCode,
      sourceHint: '粘贴短信补码',
      lastUpdatedAt: DateTime.now(),
    );
    await _upsert(updated);
    return parsed;
  }

  /// 被本地短信/通知监听触发时，尝试按单号/尾号自动补全「单号查件」卡片；命中返回 true
  Future<bool> tryBackfillFromParsedRecord(ParsedPickupRecord record) async {
    for (final item in state) {
      if (item.isCompleted) continue;
      final tn = item.trackingNumber.trim().toUpperCase();
      final tail4 = tn.length >= 4 ? tn.substring(tn.length - 4) : '';
      final fullHit = record.trackingNumber.isNotEmpty &&
          record.trackingNumber.trim().toUpperCase() == tn;
      final tailHit = record.trackingTail.isNotEmpty &&
          tail4.isNotEmpty &&
          record.trackingTail.trim().toUpperCase() == tail4 &&
          (item.effectiveCourier == CourierType.other ||
              record.courier == CourierType.other ||
              item.effectiveCourier == record.courier);

      if (fullHit || tailHit) {
        final nextIdentity = item.identityCodeManuallySet
            ? item.boundIdentityCode
            : (record.identityCodeType ?? item.boundIdentityCode);
        final updated = item.copyWith(
          pickupCode: record.pickupCode,
          stationName: record.stationName.isNotEmpty
              ? record.stationName
              : item.stationName,
          location: record.stationName.isNotEmpty
              ? record.stationName
              : item.location,
          courier: record.courier != CourierType.other
              ? record.courier
              : item.courier,
          status: PackageStatus.arrived,
          latestDescription: record.snippet.isNotEmpty
              ? record.snippet
              : item.latestDescription,
          boundIdentityCode: nextIdentity,
          sourceHint: '本地${record.channel.label}自动补全',
          lastUpdatedAt: DateTime.now(),
        );
        await _upsert(updated);
        return true;
      }
    }
    return false;
  }

  /// 用户手工绑定/切换单号卡片关联的身份码类型
  Future<void> setIdentityCodeBinding(
    String id,
    IdentityCodeType? type,
  ) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final updated = state[idx].copyWith(
      boundIdentityCode: type,
      clearBoundIdentityCode: type == null,
      identityCodeManuallySet: true,
    );
    await _upsert(updated);
  }

  Future<void> togglePickedUp(String id) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final cur = state[idx];
    final nextCompleted = !cur.isCompleted;
    final updated = cur.copyWith(
      status: nextCompleted
          ? PackageStatus.pickedUp
          : (cur.pickupCode.isNotEmpty
              ? PackageStatus.arrived
              : PackageStatus.transit),
      pickedUpAt: nextCompleted ? DateTime.now() : null,
      clearPickedUpAt: !nextCompleted,
    );
    await _upsert(updated);
  }

  Future<void> deleteItem(String id) async {
    await _store.delete(id);
    state = state.where((e) => e.id != id).toList();
  }

  Future<void> _upsert(ManualTrackingItem item) async {
    await _store.put(item);
    final idx = state.indexWhere((e) => e.id == item.id);
    final next = idx == -1
        ? [item, ...state]
        : [
            for (var i = 0; i < state.length; i++)
              if (i == idx) item else state[i],
          ];
    next.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      if (a.status.isArrived != b.status.isArrived) {
        return a.status.isArrived ? -1 : 1;
      }
      return b.addedAt.compareTo(a.addedAt);
    });
    state = next;
  }
}

final manualTrackingProvider =
    StateNotifierProvider<ManualTrackingNotifier, List<ManualTrackingItem>>(
  (ref) => ManualTrackingNotifier(ref),
);
