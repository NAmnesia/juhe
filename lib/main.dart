import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:workmanager/workmanager.dart';
import 'platform/storage/hive_adapters.dart';
import 'core/debug/debug_trace.dart';
import 'platform/storage/hive_package.dart';
import 'platform/storage/identity_code_config_store.dart';
import 'platform/storage/local_pickup_store.dart';
import 'platform/storage/manual_tracking_store.dart';
import 'platform/storage/platform_auth_store.dart';
import 'platform/storage/keep_alive_store.dart';
import 'platform/storage/pickup_point_alias_store.dart';
import 'platform/sync/sync_history_manager.dart';
import 'platform/notification/notification_adapter.dart';
import 'platform/keep_alive/keep_alive_worker.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  // 调试追踪默认开启；Release 关闭，避免生产包持续输出调试横幅。
  DebugTrace.enabled = kDebugMode;

  await _guard('Hive.initFlutter', () async {
    DebugTrace.separator('MAIN: Hive.initFlutter');
    await Hive.initFlutter();
    debugPrint('Hive.initFlutter done');
  });

  try {
    Hive
      ..registerAdapter(PackageStatusAdapter())
      ..registerAdapter(UrgencyLevelAdapter())
      ..registerAdapter(CourierTypeAdapter())
      ..registerAdapter(HivePackageAdapter());
    debugPrint('Adapters registered (4)');
  } catch (e, st) {
    DebugTrace.error('registerAdapters failed', error: e, stackTrace: st);
  }

  // 包裹 box：损坏时删除并重建空盒，绝不能让启动链抛到 runApp 之前（否则永久黑屏）
  await _guard('openBox', () async {
    try {
      final box = await Hive.openBox<HivePackage>(kPackagesBox);
      debugPrint('box.name: ${box.name}, length: ${box.length}');
    } catch (e, st) {
      DebugTrace.error('openBox failed, rebuilding empty box',
          error: e, stackTrace: st);
      try {
        await Hive.deleteBoxFromDisk(kPackagesBox);
        await Hive.openBox<HivePackage>(kPackagesBox);
      } catch (e2, st2) {
        DebugTrace.error('rebuild box failed', error: e2, stackTrace: st2);
      }
    }
  });

  await _guard('PlatformAuthStore', () async {
    await PlatformAuthStore.initialize();
  });

  await _guard('KeepAliveStore', () async {
    await KeepAliveStore.initialize();
    await KeepAliveStore().ensureSchemaVersion();
  });

  await _guard('SyncHistoryManager', () async {
    await SyncHistoryManager.initialize();
  });

  await _guard('PickupPointAliasStore', () async {
    await PickupPointAliasStore.initialize();
    await PickupPointAliasStore().ensureSchemaVersion();
  });

  // 「聚合」新增三大独立本地存储：身份码路由配置 / 单号查件独立集合 / 本地短信通知解析库
  await _guard('IdentityCodeConfigStore', () async {
    await IdentityCodeConfigStore.initialize();
  });

  await _guard('ManualTrackingStore', () async {
    await ManualTrackingStore.initialize();
  });

  await _guard('LocalPickupStore', () async {
    await LocalPickupStore.initialize();
  });

  await _guard('NotificationAdapter', () async {
    DebugTrace.separator('MAIN: NotificationAdapter');
    await NotificationAdapter().initialize();
  });

  await _guard('WorkManager', () async {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().cancelByUniqueName('keep_alive_periodic');
    await Workmanager().registerPeriodicTask(
      'keep_alive_periodic_v2',
      'keepAliveTask',
      frequency: const Duration(hours: 4),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  });

  DebugTrace.separator('MAIN: runApp');
  runApp(const ProviderScope(child: PickupApp()));
}

/// 分块启动：任一初始化失败只记录，不阻断 runApp。
Future<void> _guard(String name, Future<void> Function() action) async {
  try {
    await action();
  } catch (e, st) {
    DebugTrace.error('$name failed', error: e, stackTrace: st);
  }
}
