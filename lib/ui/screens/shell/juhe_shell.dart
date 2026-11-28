/// 「聚合」主壳（安卓手机端四栏悬浮液态玻璃胶囊导航）
///
/// 延续 D:\wenku 的 HomeShell + GlassDock 交互骨架：
/// - 01 包裹（全平台电商包裹 + 顺丰/丰巢本地散件待取置顶）
/// - 02 查件（独立单号查件栏目 + 身份码一键关联）
/// - 03 身份码（淘宝 / 菜鸟 / 拼多多身份码中心）
/// - 04 设置（平台绑定、免 Root 监听、路由配置、外观主题）
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../archive/archive_design.dart';
import '../../providers/local_capture_provider.dart';
import '../../providers/manual_tracking_provider.dart';
import '../../providers/package_provider.dart';
import '../home/home_screen.dart';
import '../identity_code/identity_code_screen.dart';
import '../settings/settings_screen.dart';
import '../tracking/tracking_screen.dart';

class JuheShell extends ConsumerStatefulWidget {
  const JuheShell({super.key});

  @override
  ConsumerState<JuheShell> createState() => _JuheShellState();
}

class _JuheShellState extends ConsumerState<JuheShell>
    with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(localCaptureProvider.notifier).initializeAndDrain();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(localCaptureProvider.notifier).refreshPermissions();
      ref.read(localCaptureProvider.notifier).drainNativeQueue();
    }
  }

  @override
  Widget build(BuildContext context) {
    final stationGroups = ref.watch(groupedPendingPackagesProvider);
    final pickupCount = stationGroups.fold<int>(
      0,
      (sum, g) => sum + g.packages.length,
    );
    final activeTrackings = ref
        .watch(manualTrackingProvider)
        .where((item) => !item.isCompleted)
        .length;

    return Scaffold(
      backgroundColor: ArchiveDesign.bgOf(context),
      body: Stack(
        fit: StackFit.expand,
        children: [
          IndexedStack(
            index: _index,
            children: [
              HomeScreen(
                embeddedInShell: true,
                onOpenIdentityHub: () => setState(() => _index = 2),
                onOpenSettingsTab: () => setState(() => _index = 3),
              ),
              const TrackingScreen(),
              const IdentityCodeScreen(),
              const SettingsScreen(embeddedInShell: true),
            ],
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: ArchiveGlassDock(
              selectedIndex: _index,
              onSelected: (i) => setState(() => _index = i),
              items: [
                ArchiveGlassDockItem(
                  icon: Icons.inventory_2_outlined,
                  activeIcon: Icons.inventory_2_rounded,
                  label: '包裹',
                  badgeCount: pickupCount,
                ),
                ArchiveGlassDockItem(
                  icon: Icons.manage_search_outlined,
                  activeIcon: Icons.manage_search_rounded,
                  label: '查件',
                  badgeCount: activeTrackings,
                ),
                const ArchiveGlassDockItem(
                  icon: Icons.qr_code_2_outlined,
                  activeIcon: Icons.qr_code_2_rounded,
                  label: '身份码',
                ),
                const ArchiveGlassDockItem(
                  icon: Icons.tune_outlined,
                  activeIcon: Icons.tune_rounded,
                  label: '设置',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
