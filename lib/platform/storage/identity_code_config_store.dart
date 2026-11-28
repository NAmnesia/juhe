/// 身份码分平台打开模式与路由配置本地持久化（Hive）
library;

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../core/models/identity_code.dart';

const String kIdentityCodeConfigBox = 'identity_code_config';

class IdentityCodeConfigStore {
  static const String _boxName = kIdentityCodeConfigBox;
  static const String _platformModesKey = 'platform_open_modes';
  static const String _routesKey = 'routes';

  Box? _box;

  static Future<void> initialize() async {
    if (!Hive.isBoxOpen(_boxName)) {
      try {
        await Hive.openBox(_boxName);
      } catch (e) {
        debugPrint('[IdentityCodeConfigStore] openBox failed: $e');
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

  Map<IdentityCodeType, IdentityOpenMode> readAllOpenModes() {
    final raw = _safeBox?.get(_platformModesKey);
    final rawMap = raw is Map ? raw : const {};
    return {
      for (final type in IdentityCodeType.values)
        type: IdentityOpenModeX.fromKey(
          rawMap[type.name]?.toString(),
          fallback: IdentityCodeDefaults.defaultOpenModeFor(type),
        ),
    };
  }

  IdentityOpenMode getOpenModeFor(IdentityCodeType type) {
    return readAllOpenModes()[type] ??
        IdentityCodeDefaults.defaultOpenModeFor(type);
  }

  Future<void> setOpenModeFor(
    IdentityCodeType type,
    IdentityOpenMode mode,
  ) async {
    await _ensureInit();
    final box = _safeBox;
    if (box == null) return;
    final current = readAllOpenModes();
    current[type] = mode;
    await box.put(_platformModesKey, {
      for (final e in current.entries) e.key.name: e.value.key,
    });
  }

  Map<IdentityCodeType, IdentityCodeRouteConfig> readAllRoutes() {
    final raw = _safeBox?.get(_routesKey);
    final rawMap = raw is Map ? raw : const {};
    return {
      for (final type in IdentityCodeType.values)
        type: IdentityCodeRouteConfig.fromJson(
          type,
          rawMap[type.name] is Map ? rawMap[type.name] as Map : null,
        ),
    };
  }

  IdentityCodeRouteConfig getRoute(IdentityCodeType type) {
    return readAllRoutes()[type] ?? IdentityCodeDefaults.forType(type);
  }

  Future<void> saveRoute(IdentityCodeRouteConfig config) async {
    await _ensureInit();
    final box = _safeBox;
    if (box == null) return;
    final current = readAllRoutes();
    current[config.type] = config;
    await box.put(_routesKey, {
      for (final entry in current.entries) entry.key.name: entry.value.toJson(),
    });
  }

  Future<void> resetRoute(IdentityCodeType type) async {
    await saveRoute(IdentityCodeDefaults.forType(type));
  }

  Future<void> resetAll() async {
    await _ensureInit();
    final box = _safeBox;
    if (box == null) return;
    await box.delete(_platformModesKey);
    await box.delete(_routesKey);
  }
}
