/// 本地取件码解析库、自定义正则规则及应用外观配置持久化（Hive）
library;

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/parser/local_pickup_parser.dart';

const String kLocalCaptureBox = 'local_capture_store';

class LocalPickupStore {
  static const String _boxName = kLocalCaptureBox;
  static const String _recordsKey = 'parsed_records';
  static const String _rulesKey = 'custom_rules';
  static const String _smsEnabledKey = 'sms_capture_enabled';
  static const String _notifEnabledKey = 'notif_capture_enabled';
  static const String _themeModeKey = 'app_theme_mode';

  Box? _box;

  static Future<void> initialize() async {
    if (!Hive.isBoxOpen(_boxName)) {
      try {
        await Hive.openBox(_boxName);
      } catch (e) {
        debugPrint('[LocalPickupStore] openBox failed: $e');
      }
    }
  }

  Box? get _safeBox {
    if (_box != null && _box!.isOpen) return _box;
    try {
      if (Hive.isBoxOpen(_boxName)) {
        _box = Hive.box(_boxName);
        return _box;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _ensureInit() async {
    if (_safeBox != null) return;
    try {
      _box = Hive.isBoxOpen(_boxName)
          ? Hive.box(_boxName)
          : await Hive.openBox(_boxName);
    } catch (_) {}
  }

  bool getSmsEnabled() => _safeBox?.get(_smsEnabledKey) == true;
  bool getNotificationEnabled() => _safeBox?.get(_notifEnabledKey) == true;

  Future<void> setSmsEnabled(bool value) async {
    await _ensureInit();
    await _safeBox?.put(_smsEnabledKey, value);
  }

  Future<void> setNotificationEnabled(bool value) async {
    await _ensureInit();
    await _safeBox?.put(_notifEnabledKey, value);
  }

  ThemeMode getThemeMode() {
    switch (_safeBox?.get(_themeModeKey)?.toString()) {
      case 'dark':
        return ThemeMode.dark;
      case 'light':
        return ThemeMode.light;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _ensureInit();
    await _safeBox?.put(_themeModeKey, mode.name);
  }

  List<ParsedPickupRecord> readRecords() {
    final raw = _safeBox?.get(_recordsKey);
    if (raw is! List) return const [];
    final out = <ParsedPickupRecord>[];
    for (final item in raw) {
      if (item is Map) {
        try {
          out.add(ParsedPickupRecord.fromJson(item));
        } catch (_) {}
      }
    }
    out.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    return out;
  }

  Future<void> saveRecords(List<ParsedPickupRecord> records) async {
    await _ensureInit();
    // 最多保留最近 120 条本地解析记录
    final trimmed = records.length > 120 ? records.sublist(0, 120) : records;
    await _safeBox?.put(
      _recordsKey,
      [for (final r in trimmed) r.toJson()],
    );
  }

  List<CustomPickupRule> readRules() {
    final raw = _safeBox?.get(_rulesKey);
    if (raw is! List) return const [];
    final out = <CustomPickupRule>[];
    for (final item in raw) {
      if (item is Map) {
        try {
          out.add(CustomPickupRule.fromJson(item));
        } catch (_) {}
      }
    }
    return out;
  }

  Future<void> saveRules(List<CustomPickupRule> rules) async {
    await _ensureInit();
    await _safeBox?.put(
      _rulesKey,
      [for (final r in rules) r.toJson()],
    );
  }
}
