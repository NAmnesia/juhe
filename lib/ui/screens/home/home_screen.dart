/// 「聚合」包裹首页（Tab 01 / PARCEL INDEX）
///
/// 融合 D:\wenku 档案式视觉与液态玻璃设计语言：
/// - 顶栏构成主义方章「聚」+ 同步与设置圆钮
/// - 首页快捷身份码面板（淘宝 / 菜鸟 / 拼多多身份码一键出示）
/// - 「待取件」置顶分组（全平台电商件 + 顺丰/丰巢/散件本地取件码）
/// - 拼多多内置商城入口（免双端互踢）+ 在途列表 + 已完成二级面板
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/engine/platform_auth_status.dart'
    show kLoginExpiredSignals, PlatformAuthStatus;
import '../../../core/engine/station_grouping.dart';
import '../../../core/models/identity_code.dart';
import '../../../platform/connectors/connector_manager.dart';
import '../../../platform/keep_alive/keep_alive_controller.dart';
import '../../../platform/notification/notification_adapter.dart';
import '../../../platform/sync/background_sync_service.dart';
import '../../archive/archive_design.dart';
import '../../components/glass_backdrop.dart';
import '../../components/glass_surface.dart';
import '../../components/platform_status_bar.dart';
import '../../constants/app_constants.dart';
import '../../providers/package_provider.dart';
import '../../providers/platform_auth_status_provider.dart';
import '../../theme/glass_tokens.dart';
import '../../theme/motion.dart';
import '../identity_code/identity_code_launcher.dart';
import '../login/platform_login_flow.dart';
import '../settings/settings_screen.dart';
import 'widgets/animated_package_list.dart';
import 'widgets/completed_packages_sheet.dart';
import 'widgets/hero_stats_dashboard.dart';
import 'widgets/station_group_header.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final bool embeddedInShell;
  final VoidCallback? onOpenIdentityHub;
  final VoidCallback? onOpenSettingsTab;

  const HomeScreen({
    super.key,
    this.embeddedInShell = false,
    this.onOpenIdentityHub,
    this.onOpenSettingsTab,
  });

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  BackgroundSyncService? _backgroundSyncService;
  late final AnimationController _spinController;
  bool _justSynced = false;
  Timer? _justSyncedTimer;
  final Set<String> _collapsedStations = {};

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _syncSpin(ref.read(syncStateProvider));

      if (!ref.read(packageListProvider.notifier).persistenceAvailable) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('本地存储不可用，包裹暂存于内存，重启后可能丢失'),
            duration: Duration(seconds: 6),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      _backgroundSyncService = BackgroundSyncService(ref);
      _backgroundSyncService!.initialize();

      await NotificationAdapter().ensurePermission();
      if (!mounted) return;

      ref.read(keepAliveControllerProvider.notifier).start();
    });
  }

  @override
  void dispose() {
    _justSyncedTimer?.cancel();
    _spinController.dispose();
    _backgroundSyncService?.dispose();
    super.dispose();
  }

  Future<void> _runSync() async {
    final manager = ref.read(connectorManagerProvider);
    final refreshCompleter = Completer<void>();

    final syncFuture = manager.syncAll(
      force: true,
      onEarlyProgress: () {
        if (!refreshCompleter.isCompleted) {
          refreshCompleter.complete();
        }
      },
    );

    syncFuture.whenComplete(() {
      if (!refreshCompleter.isCompleted) {
        refreshCompleter.complete();
      }
      if (!mounted) return;
      final issue = manager.lastIssue;
      if (issue != null) {
        final loginExpired = kLoginExpiredSignals.any(issue.contains);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(issue),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
            persist: false,
            action: loginExpired
                ? SnackBarAction(
                    label: '去重新登录',
                    onPressed: () {
                      if (!mounted) return;
                      if (widget.onOpenSettingsTab != null) {
                        widget.onOpenSettingsTab!();
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      }
                    },
                  )
                : SnackBarAction(
                    label: '重试',
                    onPressed: () {
                      if (mounted) _runSync();
                    },
                  ),
          ),
        );
      }
    }).catchError((Object e, StackTrace st) {
      debugPrint('[Home] sync failed: $e');
      if (!refreshCompleter.isCompleted) {
        refreshCompleter.complete();
      }
      return 0;
    });

    final timeout = Future.delayed(const Duration(milliseconds: 3500));
    await Future.any([refreshCompleter.future, timeout]);
  }

  void _syncSpin(bool isSyncing) {
    if (!mounted) return;
    if (isSyncing) {
      if (!_spinController.isAnimating && !Motion.reduce(context)) {
        _spinController.repeat();
      }
    } else if (_spinController.isAnimating) {
      _spinController.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_spinController.isAnimating && Motion.reduce(context)) {
      _spinController.stop();
    }
  }

  void _flashSynced() {
    _justSyncedTimer?.cancel();
    setState(() => _justSynced = true);
    _justSyncedTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _justSynced = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final stationGroups = ref.watch(groupedPendingPackagesProvider);
    final inTransitPackages = ref.watch(inTransitPackagesProvider);
    final completedCount = ref.watch(
      completedPackagesProvider.select((l) => l.length),
    );
    final isSyncing = ref.watch(syncStateProvider);
    final allUnbound = kPlatforms.every(
      (p) =>
          ref.watch(platformAuthStatusProvider(p.id)) ==
          PlatformAuthStatus.unbound,
    );

    ref.listen<bool>(syncStateProvider, (previous, next) {
      if (previous == true && next == false) _flashSynced();
      _syncSpin(next);
    });

    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final now = DateTime.now();
    final todayStr = '${now.month}月${now.day}日 星期${weekdays[now.weekday - 1]}';
    final pickupCount = stationGroups.fold<int>(
      0,
      (sum, g) => sum + g.packages.length,
    );
    final hasPending = pickupCount > 0 || inTransitPackages.isNotEmpty;
    final bottomClearance = widget.embeddedInShell
        ? ArchiveDesign.dockClearance + MediaQuery.paddingOf(context).bottom
        : AppSpacing.xxl + MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const GlassBackdrop(),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: ArchiveDesign.inkOf(context),
              backgroundColor: ArchiveDesign.surfaceOf(context),
              onRefresh: () async {
                HapticFeedback.lightImpact();
                await _runSync();
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader(todayStr, isSyncing)),

                  // 快捷身份码一键出示栏（淘宝 / 菜鸟 / 拼多多身份码）
                  SliverToBoxAdapter(child: _buildQuickIdentityBar(context)),

                  // ① 平台登录状态条（需重登 / 同步失败 / 去绑定）
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        0,
                        AppSpacing.xl,
                        AppSpacing.sm,
                      ),
                      child: PlatformStatusBar(),
                    ),
                  ),

                  // 全部未绑定：横幅引导，本地包裹仍在下面
                  if (allUnbound)
                    const SliverToBoxAdapter(child: _BindBanner()),

                  // Hero：有在途件才出现，与下方空态互斥
                  if (hasPending)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.xl,
                          AppSpacing.xs,
                          AppSpacing.xl,
                          AppSpacing.md,
                        ),
                        child: HeroStatsDashboard(),
                      ),
                    ),

                  // 拼多多内置商城入口（免双端互踢）
                  SliverToBoxAdapter(child: _buildPddEntry(context)),

                  // 无待取/在途但有已完成：保留右侧已完成入口
                  if (!hasPending && completedCount > 0)
                    SliverToBoxAdapter(
                      child: _completedOnlyBar(completedCount),
                    ),

                  // 空状态：仅在无待取/在途时出现
                  SliverToBoxAdapter(
                    child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.normal),
                      switchInCurve: Motion.standard,
                      switchOutCurve: Motion.exit,
                      transitionBuilder: (child, animation) => SizeTransition(
                        sizeFactor: animation,
                        axisAlignment: -1.0,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: hasPending
                          ? const SizedBox.shrink(
                              key: ValueKey('packages_present'),
                            )
                          : _buildEmptyState(isSyncing),
                    ),
                  ),

                  // ② 待取件：按取件点分组（含顺丰/丰巢/本地短信散件）
                  if (pickupCount > 0) ...[
                    SliverToBoxAdapter(
                      child: _sectionTitle(
                        '待取件',
                        pickupCount,
                        archiveCode: '01 / READY FOR PICKUP',
                        completedCount: completedCount,
                      ),
                    ),
                    for (final group in stationGroups)
                      ..._stationGroupSlivers(group),
                  ],

                  // ③ 在途：扁平列表
                  if (inTransitPackages.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: _sectionTitle(
                        '在途',
                        inTransitPackages.length,
                        archiveCode: '02 / IN TRANSIT',
                        completedCount: pickupCount == 0 ? completedCount : 0,
                      ),
                    ),
                    AnimatedPackageList(
                      packages: inTransitPackages,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.xs,
                        AppSpacing.xl,
                        AppSpacing.lg,
                      ),
                    ),
                  ],

                  SliverToBoxAdapter(
                    child: SizedBox(height: bottomClearance),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickIdentityBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: ArchiveDesign.surfaceOf(context),
          borderRadius: ArchiveDesign.panelRadiusAll,
          border: Border.all(
            color: ArchiveDesign.hairlineOf(context),
            width: 0.6,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ArchiveCode('ID PASS · 一键出示身份码'),
                const Spacer(),
                if (widget.onOpenIdentityHub != null)
                  InkWell(
                    onTap: widget.onOpenIdentityHub,
                    child: Text(
                      '全部配置',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ArchiveDesign.mutedOf(context),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final type in IdentityCodeType.values) ...[
                  if (type != IdentityCodeType.values.first)
                    const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      color: ArchiveDesign.sunkenOf(context),
                      borderRadius: ArchiveDesign.chipRadiusAll,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          IdentityCodeLauncher.open(context, ref, type);
                        },
                        borderRadius: ArchiveDesign.chipRadiusAll,
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            borderRadius: ArchiveDesign.chipRadiusAll,
                            border: Border.all(
                              color: ArchiveDesign.hairlineOf(context),
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.qr_code_2_rounded,
                                size: 14,
                                color: type == IdentityCodeType.pinduoduo
                                    ? ArchiveDesign.constructivistRed
                                    : scheme.onSurface,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  type.shortName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(
    String label,
    int count, {
    required String archiveCode,
    int completedCount = 0,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.sm,
      ),
      child: ArchiveSection(
        title: '$label ($count)',
        code: archiveCode,
        trailing: completedCount > 0 ? _completedChip(completedCount) : null,
      ),
    );
  }

  Widget _completedOnlyBar(int completedCount) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.sm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [_completedChip(completedCount)],
      ),
    );
  }

  Widget _completedChip(int completedCount) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          CompletedPackagesSheet.show(context);
        },
        borderRadius: GlassTokens.radiusCapsuleAll,
        child: LightGlassSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 5,
          ),
          borderRadius: GlassTokens.radiusCapsuleAll,
          blurSigma: 14,
          boxShadow: GlassTokens.lightGlassShadow,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '已完成 ($completedCount)',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: scheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _stationGroupSlivers(StationGroup group) {
    final collapsed = _collapsedStations.contains(group.name);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: StationGroupHeader(
            group: group,
            collapsed: collapsed,
            onToggle: () {
              setState(() {
                if (collapsed) {
                  _collapsedStations.remove(group.name);
                } else {
                  _collapsedStations.add(group.name);
                }
              });
            },
          ),
        ),
      ),
      if (!collapsed)
        AnimatedPackageList(
          key: ValueKey('station_${group.name}'),
          packages: group.packages,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.sm,
          ),
        ),
    ];
  }

  Widget _buildHeader(String todayStr, bool isSyncing) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.sm,
      ),
      child: ArchiveMasthead(
        title: '聚合',
        code: '01 / PARCEL INDEX · $todayStr',
        brand: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildSyncAction(isSyncing),
            if (!widget.embeddedInShell) ...[
              const SizedBox(width: AppSpacing.sm),
              _GlassIconButton(
                tooltip: '平台账号绑定与设置',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
                icon: Icon(
                  Icons.tune_rounded,
                  size: 19,
                  color: ArchiveDesign.inkOf(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSyncAction(bool isSyncing) {
    final Widget icon;
    if (_justSynced) {
      icon = const Icon(
        Icons.check_circle_rounded,
        size: 19,
        color: AppColors.statusPickedUp,
      );
    } else {
      icon = RotationTransition(
        turns: _spinController,
        child: Icon(
          Icons.sync_rounded,
          size: 19,
          color: ArchiveDesign.inkOf(context),
        ),
      );
    }

    return _GlassIconButton(
      onPressed: isSyncing
          ? null
          : () async {
              HapticFeedback.lightImpact();
              await _runSync();
            },
      icon: icon,
      tooltip: _justSynced ? '已同步' : (isSyncing ? '同步中...' : '一键同步包裹'),
    );
  }

  Widget _buildPddEntry(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            IdentityCodeLauncher.openOfficialPddApp(context);
          },
          borderRadius: ArchiveDesign.panelRadiusAll,
          child: LightGlassSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 11,
            ),
            borderRadius: ArchiveDesign.panelRadiusAll,
            borderColor: ArchiveDesign.hairlineOf(context),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: ArchiveDesign.constructivistRed,
                    borderRadius: ArchiveDesign.chipRadiusAll,
                  ),
                  child: const Icon(
                    Icons.open_in_new_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '跳转拼多多官方 App',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '直达多多驿站身份码与包裹页，不抢占手机端登录态',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: ArchiveDesign.mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: ArchiveDesign.mutedOf(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isSyncing) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      key: const ValueKey('pending_empty_state'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      child: ArchiveRegistration(
        child: LightGlassSurface(
          padding: const EdgeInsets.all(AppSpacing.xxxl),
          borderRadius: GlassTokens.radiusAll,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 46,
                color: ArchiveDesign.mutedOf(context),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('暂无待取快件', style: text.titleMedium),
              const SizedBox(height: 6),
              Text(
                '下拉同步电商包裹，或在设置页开启本地短信/通知识别自动汇总顺丰与丰巢取件码',
                textAlign: TextAlign.center,
                style: text.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: isSyncing
                    ? null
                    : () async {
                        HapticFeedback.lightImpact();
                        await _runSync();
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.onSurface,
                  foregroundColor: scheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: ArchiveDesign.panelRadiusAll,
                  ),
                ),
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: const Text('一键同步'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _GlassIconButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: GlassChrome(
            padding: const EdgeInsets.all(9),
            borderRadius: AppRadius.pillAll,
            fill: ArchiveDesign.isDark(context)
                ? ArchiveDesign.darkSurface.withValues(alpha: 0.85)
                : GlassTokens.fillSoft,
            blurSigma: GlassTokens.blurSigmaSoft,
            boxShadow: const [],
            child: SizedBox(width: 22, height: 22, child: Center(child: icon)),
          ),
        ),
      ),
    );
  }
}

class _BindBanner extends ConsumerWidget {
  const _BindBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.sm,
      ),
      child: ContentSurface(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        borderRadius: GlassTokens.radiusAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ArchiveCode('ACCOUNT LINK'),
            const SizedBox(height: 4),
            Text(
              '绑定拼多多 / 京东 / 淘宝，包裹自动出现在这里',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final p in kPlatforms)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.brandColor,
                      side: BorderSide(
                        color: p.brandColor.withValues(alpha: 0.45),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: ArchiveDesign.panelRadiusAll,
                      ),
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => openPlatformLogin(
                      context,
                      ref,
                      platform: p.id,
                      displayName: p.displayName,
                      brandColor: p.brandColor,
                    ),
                    child: Text(
                      '绑定${p.shortName}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
