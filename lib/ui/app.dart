import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/notification/notification_adapter.dart';
import 'providers/identity_code_provider.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/shell/juhe_shell.dart';
import 'theme/app_theme.dart';

/// 全局 Navigator：通知点击时回调里没有 `BuildContext`，需要它来发起导航
final appNavigatorKey = GlobalKey<NavigatorState>();

class PickupApp extends ConsumerStatefulWidget {
  const PickupApp({super.key});

  @override
  ConsumerState<PickupApp> createState() => _PickupAppState();
}

class _PickupAppState extends ConsumerState<PickupApp> {
  @override
  void initState() {
    super.initState();
    NotificationAdapter.pendingRoute.addListener(_consumePendingRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumePendingRoute());
  }

  @override
  void dispose() {
    NotificationAdapter.pendingRoute.removeListener(_consumePendingRoute);
    super.dispose();
  }

  void _consumePendingRoute() {
    final payload = NotificationAdapter.pendingRoute.value;
    if (payload == null) return;

    NotificationAdapter.pendingRoute.value = null;

    if (NotificationAdapter.expiredPlatformFromPayload(payload) != null) {
      appNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(appThemeModeProvider);
    return MaterialApp(
      title: '聚合',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      navigatorKey: appNavigatorKey,
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.systemUiOverlayStyle(brightness),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const JuheShell(),
    );
  }
}
