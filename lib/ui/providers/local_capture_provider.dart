/// 本地短信 & 系统通知栏取件码监听、解析、去重与跨模块融合控制器
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package.dart';
import '../../core/models/package_status.dart';
import '../../core/parser/local_pickup_parser.dart';
import '../../platform/local_capture/local_capture_bridge.dart';
import '../../platform/storage/local_pickup_store.dart';
import 'manual_tracking_provider.dart';
import 'package_provider.dart';

class LocalCaptureState {
  final bool smsEnabled;
  final bool notifEnabled;
  final bool smsPermissionGranted;
  final bool notificationListenerEnabled;
  final List<ParsedPickupRecord> records;
  final List<CustomPickupRule> customRules;
  final bool scanning;

  const LocalCaptureState({
    this.smsEnabled = false,
    this.notifEnabled = false,
    this.smsPermissionGranted = false,
    this.notificationListenerEnabled = false,
    this.records = const [],
    this.customRules = const [],
    this.scanning = false,
  });

  LocalCaptureState copyWith({
    bool? smsEnabled,
    bool? notifEnabled,
    bool? smsPermissionGranted,
    bool? notificationListenerEnabled,
    List<ParsedPickupRecord>? records,
    List<CustomPickupRule>? customRules,
    bool? scanning,
  }) {
    return LocalCaptureState(
      smsEnabled: smsEnabled ?? this.smsEnabled,
      notifEnabled: notifEnabled ?? this.notifEnabled,
      smsPermissionGranted: smsPermissionGranted ?? this.smsPermissionGranted,
      notificationListenerEnabled:
          notificationListenerEnabled ?? this.notificationListenerEnabled,
      records: records ?? this.records,
      customRules: customRules ?? this.customRules,
      scanning: scanning ?? this.scanning,
    );
  }
}

class LocalCaptureIngestOutcome {
  final ParsedPickupRecord? record;
  final bool mergedIntoManualTracking;
  final bool mergedIntoExistingPackage;
  final bool createdStandalonePackage;

  const LocalCaptureIngestOutcome({
    this.record,
    this.mergedIntoManualTracking = false,
    this.mergedIntoExistingPackage = false,
    this.createdStandalonePackage = false,
  });

  bool get matched => record != null;

  String get summary {
    final r = record;
    if (r == null) return '未在文本中识别到快递取件码';
    if (mergedIntoManualTracking) {
      return '已提取 ${r.sourceTag} 取件码 ${r.pickupCode} 并自动补全至「单号查件」';
    }
    if (mergedIntoExistingPackage) {
      return '已提取 ${r.sourceTag} 取件码 ${r.pickupCode} 并融合至已有包裹';
    }
    return '已提取 ${r.sourceTag} 取件码 ${r.pickupCode} 并置顶至首页待取件';
  }
}

class LocalCaptureNotifier extends StateNotifier<LocalCaptureState> {
  final Ref _ref;
  final LocalPickupStore _store;
  final LocalCaptureBridge _bridge;
  StreamSubscription<RawCaptureEvent>? _liveSub;
  bool _started = false;

  LocalCaptureNotifier(
    this._ref, {
    LocalPickupStore? store,
    LocalCaptureBridge? bridge,
  })  : _store = store ?? LocalPickupStore(),
        _bridge = bridge ?? LocalCaptureBridge(),
        super(
          LocalCaptureState(
            smsEnabled: (store ?? LocalPickupStore()).getSmsEnabled(),
            notifEnabled: (store ?? LocalPickupStore()).getNotificationEnabled(),
            records: (store ?? LocalPickupStore()).readRecords(),
            customRules: (store ?? LocalPickupStore()).readRules(),
          ),
        );

  Future<void> initializeAndDrain() async {
    await refreshPermissions();
    await _bridge.setCapturePrefs(
      smsEnabled: state.smsEnabled,
      notifEnabled: state.notifEnabled,
    );
    if (!_started) {
      _started = true;
      _liveSub = _bridge.liveEvents().listen((event) {
        final channel = event.channel == 'sms'
            ? CaptureSourceChannel.sms
            : CaptureSourceChannel.notification;
        ingestRawText(
          event.body,
          sender: event.sender,
          channel: channel,
          timestamp: event.timestamp,
        );
      });
    }
    await drainNativeQueue();
  }

  Future<void> refreshPermissions() async {
    final perm = await _bridge.getPermissionStatus();
    if (!mounted) return;
    state = state.copyWith(
      smsPermissionGranted: perm.smsGranted,
      notificationListenerEnabled: perm.notificationListenerEnabled,
    );
  }

  Future<bool> setSmsEnabled(bool enabled) async {
    if (enabled) {
      final granted = await _bridge.requestSmsPermission();
      await refreshPermissions();
      if (!granted) return false;
    }
    await _store.setSmsEnabled(enabled);
    state = state.copyWith(smsEnabled: enabled);
    await _bridge.setCapturePrefs(
      smsEnabled: state.smsEnabled,
      notifEnabled: state.notifEnabled,
    );
    return true;
  }

  Future<void> setNotificationEnabled(bool enabled) async {
    await _store.setNotificationEnabled(enabled);
    state = state.copyWith(notifEnabled: enabled);
    await _bridge.setCapturePrefs(
      smsEnabled: state.smsEnabled,
      notifEnabled: state.notifEnabled,
    );
    if (enabled && !state.notificationListenerEnabled) {
      await _bridge.openNotificationListenerSettings();
    }
  }

  Future<void> openNotificationSettings() async {
    await _bridge.openNotificationListenerSettings();
  }

  Future<int> drainNativeQueue() async {
    final pending = await _bridge.drainPendingCaptures();
    var count = 0;
    for (final ev in pending) {
      final channel = ev.channel == 'sms'
          ? CaptureSourceChannel.sms
          : CaptureSourceChannel.notification;
      final out = await ingestRawText(
        ev.body,
        sender: ev.sender,
        channel: channel,
        timestamp: ev.timestamp,
      );
      if (out.matched) count++;
    }
    return count;
  }

  /// 一键扫描最近 N 天本地快递短信（完全本地运行）
  Future<int> scanRecentSms({int days = 7}) async {
    if (!state.smsPermissionGranted) {
      final ok = await _bridge.requestSmsPermission();
      await refreshPermissions();
      if (!ok) return 0;
    }
    state = state.copyWith(scanning: true);
    try {
      final rawList = await _bridge.scanRecentSms(days: days);
      var matchedCount = 0;
      for (final ev in rawList) {
        final out = await ingestRawText(
          ev.body,
          sender: ev.sender,
          channel: CaptureSourceChannel.sms,
          timestamp: ev.timestamp,
        );
        if (out.matched) matchedCount++;
      }
      return matchedCount;
    } finally {
      if (mounted) state = state.copyWith(scanning: false);
    }
  }

  /// 核心融合引擎：解析文本 → 写入本地取件码库 → 智能去重并融合到「单号查件」或「首页包裹」
  Future<LocalCaptureIngestOutcome> ingestRawText(
    String rawText, {
    String sender = '',
    CaptureSourceChannel channel = CaptureSourceChannel.manualPaste,
    DateTime? timestamp,
  }) async {
    final record = LocalPickupParser.parse(
      rawText,
      sender: sender,
      channel: channel,
      timestamp: timestamp,
      customRules: state.customRules,
    );
    if (record == null) {
      return const LocalCaptureIngestOutcome();
    }

    // 1. 存入本地解析库（按 id 或同码+同来源去重）
    final deduped = [
      record,
      for (final old in state.records)
        if (old.id != record.id &&
            !(old.pickupCode == record.pickupCode &&
                old.sourceTag == record.sourceTag))
          old,
    ];
    await _store.saveRecords(deduped);
    state = state.copyWith(records: deduped);

    // 2. 尝试回填「单号查件」独立栏目
    final mergedTracking = await _ref
        .read(manualTrackingProvider.notifier)
        .tryBackfillFromParsedRecord(record);

    // 3. 尝试与现有「电商同步包裹」智能去重匹配（按完整单号 / 尾号后4位+承运商 / 取件码）
    final packages = _ref.read(packageListProvider);
    final packageNotifier = _ref.read(packageListProvider.notifier);

    Package? matchedExisting;
    for (final pkg in packages) {
      if (pkg.status.isCompleted) continue;
      final tn = pkg.trackingNumber.trim().toUpperCase();
      if (record.trackingNumber.isNotEmpty &&
          tn == record.trackingNumber.trim().toUpperCase()) {
        matchedExisting = pkg;
        break;
      }
      if (record.trackingTail.isNotEmpty &&
          tn.length >= 4 &&
          tn.endsWith(record.trackingTail.trim().toUpperCase())) {
        final carrierOk = pkg.effectiveCourier == CourierType.other ||
            record.courier == CourierType.other ||
            pkg.effectiveCourier == record.courier;
        if (carrierOk) {
          matchedExisting = pkg;
          break;
        }
      }
      if (pkg.pickupCode.trim().isNotEmpty &&
          pkg.pickupCode.trim() == record.pickupCode.trim()) {
        matchedExisting = pkg;
        break;
      }
    }

    if (matchedExisting != null) {
      // 命中已有电商包裹：仅补全取件码、驿站、紧迫度，不产生重复条目
      packageNotifier.addPackage(
        Package(
          id: matchedExisting.id,
          trackingNumber: matchedExisting.trackingNumber.isNotEmpty
              ? matchedExisting.trackingNumber
              : record.trackingNumber,
          courier: matchedExisting.courier != CourierType.other
              ? matchedExisting.courier
              : record.courier,
          pickupCode: record.pickupCode,
          stationName: record.stationName,
          location: record.stationName,
          description: matchedExisting.description.isNotEmpty
              ? matchedExisting.description
              : record.snippet,
          urgency: record.isOverdueWarning
              ? UrgencyLevel.urgent
              : UrgencyLevel.warning,
          status: PackageStatus.arrived,
          addedAt: matchedExisting.addedAt,
          arrivedAt: matchedExisting.arrivedAt ?? record.capturedAt,
          platform: matchedExisting.platform,
          goodsName: matchedExisting.goodsName,
        ),
      );
      return LocalCaptureIngestOutcome(
        record: record,
        mergedIntoManualTracking: mergedTracking,
        mergedIntoExistingPackage: true,
      );
    }

    // 4. 若已被「单号查件」命中且未在首页列表中，则不强行制造重复项；否则作为独立散件置顶首页待取件
    if (mergedTracking) {
      return LocalCaptureIngestOutcome(
        record: record,
        mergedIntoManualTracking: true,
      );
    }

    final standalonePkg = Package(
      id: record.id,
      trackingNumber: record.trackingNumber,
      courier: record.courier,
      pickupCode: record.pickupCode,
      stationName: record.stationName,
      location: record.stationName,
      description: record.snippet,
      urgency:
          record.isOverdueWarning ? UrgencyLevel.urgent : UrgencyLevel.warning,
      status: PackageStatus.arrived,
      addedAt: record.capturedAt,
      arrivedAt: record.capturedAt,
      goodsName: '${record.sourceTag}待取包裹',
      platform: record.platformCode,
    );
    packageNotifier.addPackage(standalonePkg);
    debugPrint('[LocalCapture] Created standalone pickup card (${record.platformCode})');
    return LocalCaptureIngestOutcome(
      record: record,
      createdStandalonePackage: true,
    );
  }

  Future<void> addCustomRule(CustomPickupRule rule) async {
    final next = [rule, ...state.customRules];
    await _store.saveRules(next);
    state = state.copyWith(customRules: next);
  }

  Future<void> toggleCustomRule(String id, bool enabled) async {
    final next = [
      for (final r in state.customRules)
        if (r.id == id) r.copyWith(enabled: enabled) else r,
    ];
    await _store.saveRules(next);
    state = state.copyWith(customRules: next);
  }

  Future<void> deleteCustomRule(String id) async {
    final next = state.customRules.where((r) => r.id != id).toList();
    await _store.saveRules(next);
    state = state.copyWith(customRules: next);
  }

  @override
  void dispose() {
    _liveSub?.cancel();
    super.dispose();
  }
}

final localCaptureProvider =
    StateNotifierProvider<LocalCaptureNotifier, LocalCaptureState>(
  (ref) => LocalCaptureNotifier(ref),
);
