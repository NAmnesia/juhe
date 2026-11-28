/// 身份码分平台配置与全局外观模式 Riverpod Provider
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/identity_code.dart';
import '../../platform/storage/identity_code_config_store.dart';
import '../../platform/storage/local_pickup_store.dart';

class IdentityCodeConfigState {
  final Map<IdentityCodeType, IdentityOpenMode> openModes;
  final Map<IdentityCodeType, IdentityCodeRouteConfig> routes;

  const IdentityCodeConfigState({
    required this.openModes,
    required this.routes,
  });

  IdentityOpenMode openModeFor(IdentityCodeType type) =>
      openModes[type] ?? IdentityCodeDefaults.defaultOpenModeFor(type);

  IdentityCodeRouteConfig routeFor(IdentityCodeType type) =>
      routes[type] ?? IdentityCodeDefaults.forType(type);

  IdentityCodeConfigState copyWith({
    Map<IdentityCodeType, IdentityOpenMode>? openModes,
    Map<IdentityCodeType, IdentityCodeRouteConfig>? routes,
  }) {
    return IdentityCodeConfigState(
      openModes: openModes ?? this.openModes,
      routes: routes ?? this.routes,
    );
  }
}

class IdentityCodeConfigNotifier extends StateNotifier<IdentityCodeConfigState> {
  final IdentityCodeConfigStore _store;

  IdentityCodeConfigNotifier({IdentityCodeConfigStore? store})
      : _store = store ?? IdentityCodeConfigStore(),
        super(
          IdentityCodeConfigState(
            openModes: (store ?? IdentityCodeConfigStore()).readAllOpenModes(),
            routes: (store ?? IdentityCodeConfigStore()).readAllRoutes(),
          ),
        );

  Future<void> setOpenModeFor(
    IdentityCodeType type,
    IdentityOpenMode mode,
  ) async {
    await _store.setOpenModeFor(type, mode);
    final next = Map<IdentityCodeType, IdentityOpenMode>.from(state.openModes)
      ..[type] = mode;
    state = state.copyWith(openModes: next);
  }

  Future<void> saveRoute(IdentityCodeRouteConfig config) async {
    await _store.saveRoute(config);
    final next = Map<IdentityCodeType, IdentityCodeRouteConfig>.from(state.routes)
      ..[config.type] = config;
    state = state.copyWith(routes: next);
  }

  Future<void> resetRoute(IdentityCodeType type) async {
    await _store.resetRoute(type);
    final next = Map<IdentityCodeType, IdentityCodeRouteConfig>.from(state.routes)
      ..[type] = IdentityCodeDefaults.forType(type);
    state = state.copyWith(routes: next);
  }

  Future<void> resetAll() async {
    await _store.resetAll();
    state = IdentityCodeConfigState(
      openModes: {
        for (final t in IdentityCodeType.values)
          t: IdentityCodeDefaults.defaultOpenModeFor(t),
      },
      routes: {
        for (final t in IdentityCodeType.values)
          t: IdentityCodeDefaults.forType(t),
      },
    );
  }
}

final identityCodeConfigProvider =
    StateNotifierProvider<IdentityCodeConfigNotifier, IdentityCodeConfigState>(
  (ref) => IdentityCodeConfigNotifier(),
);

/// 应用主题模式（浅色 / 深色 / 跟随系统）
class AppThemeModeNotifier extends StateNotifier<ThemeMode> {
  final LocalPickupStore _store;

  AppThemeModeNotifier({LocalPickupStore? store})
      : _store = store ?? LocalPickupStore(),
        super((store ?? LocalPickupStore()).getThemeMode());

  Future<void> setMode(ThemeMode mode) async {
    await _store.setThemeMode(mode);
    state = mode;
  }
}

final appThemeModeProvider =
    StateNotifierProvider<AppThemeModeNotifier, ThemeMode>(
  (ref) => AppThemeModeNotifier(),
);
