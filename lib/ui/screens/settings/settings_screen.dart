/// 设置与全渠道配置中心（Tab 04 / SYSTEM CONFIG）
///
/// 采用 D:\wenku 的 ArchiveSettingsCard 分组档案式卡片布局：
/// - S-01 电商平台账号绑定（淘宝/天猫、京东、拼多多 + 保活健康度）
/// - S-02 本地短信与通知栏识别（免 Root：顺丰/丰巢/全渠道散件）
/// - S-03 身份码路由与打开策略（内置 WebView 优先 / 跳官方 App）
/// - S-04 外观与显示（浅色 / 深色 / 跟随系统）
/// - S-05 取件点合并与数据管理
/// - S-06 关于「聚合」
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/identity_code.dart';
import '../../../core/models/platform_ids.dart';
import '../../../platform/connectors/connector_manager.dart';
import '../../../platform/keep_alive/keep_alive_controller.dart';
import '../../../platform/storage/platform_auth_store.dart';
import '../../archive/archive_design.dart';
import '../../components/platform_meta.dart';
import '../../providers/identity_code_provider.dart';
import '../../providers/local_capture_provider.dart';
import '../../providers/package_provider.dart';
import '../../providers/platform_auth_status_provider.dart';
import '../identity_code/identity_code_screen.dart';
import '../login/platform_login_flow.dart';
import 'background_sync_test_screen.dart';
import 'keep_alive_status_screen.dart';
import 'local_capture_screen.dart';
import 'pickup_point_merge_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  final bool embeddedInShell;

  const SettingsScreen({super.key, this.embeddedInShell = false});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _authStore = PlatformAuthStore();

  @override
  Widget build(BuildContext context) {
    ref.watch(syncStateProvider);
    final captureState = ref.watch(localCaptureProvider);
    final identityState = ref.watch(identityCodeConfigProvider);
    final themeMode = ref.watch(appThemeModeProvider);
    final pad = MediaQuery.paddingOf(context);
    final scheme = Theme.of(context).colorScheme;

    final bodyContent = ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        widget.embeddedInShell ? pad.top + 16 : 16,
        20,
        widget.embeddedInShell
            ? ArchiveDesign.dockClearance + pad.bottom
            : 28 + pad.bottom,
      ),
      children: [
        if (widget.embeddedInShell) ...[
          const ArchiveMasthead(
            title: '设置',
            code: '04 / SYSTEM CONFIG',
          ),
          const SizedBox(height: 18),
        ],

        // ── S-01: 电商平台账号绑定 ────────────────────────
        ArchiveSettingsCard(
          code: 'S-01',
          title: '电商平台账号绑定',
          child: Column(
            children: [
              for (final platform in kPlatformIds) ...[
                if (platform != kPlatformIds.first)
                  Divider(
                    height: 20,
                    thickness: 0.5,
                    color: ArchiveDesign.hairlineOf(context),
                  ),
                _buildPlatformRow(platform),
              ],
            ],
          ),
        ),

        // ── PDD: 拼多多账号互踢特别说明 ────────────────────
        ArchiveSettingsCard(
          code: 'PDD',
          title: '拼多多账号互踢说明（重要）',
          child: Text(
            '拼多多服务端实行单端互斥登录：若在「聚合」内登录拼多多账号，会导致手机上的官方拼多多 App 被踢下线（反之亦然）。\n'
            '• 本应用已移除拼多多内置商城，首页与身份码入口均默认直接跳转官方拼多多 App，不占用手机账号。\n'
            '• 若您日常继续使用官方拼多多 App，建议不要在上方绑定拼多多账号，而是开启下方「S-02 本地通知栏/短信监听」自动提取拼多多与多多驿站取件码。',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: ArchiveDesign.mutedOf(context),
            ),
          ),
        ),

        // ── S-02: 免 Root 本地短信与通知栏监听 ─────────────
        ArchiveSettingsCard(
          code: 'S-02',
          title: '顺丰 / 丰巢 / 散件本地识别（免 Root）',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '纯本地正则引擎，不上传任何短信或通知内容。自动捕获顺丰签收码、丰巢快递柜与散件驿站码并智能去重融合。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: ArchiveDesign.mutedOf(context),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _StatusBadge(
                    label: captureState.smsEnabled ? '短信监听：开' : '短信监听：关',
                    active: captureState.smsEnabled,
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(
                    label:
                        captureState.notifEnabled ? '通知栏监听：开' : '通知栏监听：关',
                    active: captureState.notifEnabled,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.sms_outlined,
                  color: scheme.onSurface,
                  size: 20,
                ),
                title: const Text(
                  '管理监听开关、扫描短信与自定义正则规则',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '已记录 ${captureState.records.length} 条本地取件码 · ${captureState.customRules.length} 条自定义规则',
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 19),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LocalCaptureScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // ── S-03: 身份码打开策略与路由 ─────────────────────
        ArchiveSettingsCard(
          code: 'S-03',
          title: '身份码入口与打开策略',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final t in IdentityCodeType.values)
                    _StatusBadge(
                      label:
                          '${t.shortName}：${identityState.openModeFor(t).label}',
                      active: identityState.openModeFor(t) ==
                          IdentityOpenMode.webViewFirst,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.qr_code_2_rounded,
                  color: scheme.onSurface,
                  size: 20,
                ),
                title: const Text(
                  '分平台配置身份码模式与入口链接',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  '淘宝/菜鸟默认免登直开，拼多多默认直跳官方 App；支持热更新链接',
                  style: TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 19),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const IdentityCodeScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // ── S-04: 外观与主题 ───────────────────────────────
        ArchiveSettingsCard(
          code: 'S-04',
          title: '外观与主题',
          child: Row(
            children: [
              for (final entry in const [
                (ThemeMode.system, '跟随系统'),
                (ThemeMode.light, '暖纸浅色'),
                (ThemeMode.dark, '炭灰深色'),
              ]) ...[
                if (entry.$1 != ThemeMode.system) const SizedBox(width: 8),
                Expanded(
                  child: _ArchiveSegment(
                    label: entry.$2,
                    selected: themeMode == entry.$1,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(appThemeModeProvider.notifier).setMode(entry.$1);
                    },
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── S-05: 取件点合并与数据管理 ─────────────────────
        ArchiveSettingsCard(
          code: 'S-05',
          title: '取件点与数据管理',
          child: Column(
            children: [
              _SettingsTile(
                icon: Icons.merge_type_rounded,
                title: '取件点合并',
                subtitle: '把同一驿站或快递柜的不同叫法合并成一组',
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PickupPointMergeScreen(),
                    ),
                  );
                },
              ),
              _hairline(context),
              _SettingsTile(
                icon: Icons.favorite_outline_rounded,
                title: '平台保活状态',
                subtitle: '查看登录态健康度、WorkManager 后台续期与电池优化',
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const KeepAliveStatusScreen(),
                    ),
                  );
                },
              ),
              _hairline(context),
              _SettingsTile(
                icon: Icons.sync_rounded,
                title: '从已绑平台同步',
                subtitle: '立即检查并聚合三平台在途订单',
                onTap: () async {
                  HapticFeedback.lightImpact();
                  final messenger = ScaffoldMessenger.of(context);
                  final manager = ref.read(connectorManagerProvider);
                  if (!widget.embeddedInShell) Navigator.pop(context);
                  await manager.syncAll();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(manager.lastIssue ?? '已同步最新物流状态'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
              _hairline(context),
              _SettingsTile(
                icon: Icons.refresh_rounded,
                title: '强制重拉订单详情',
                subtitle: '忽略 24 小时与已签收跳过，重新拉取全部订单',
                onTap: () async {
                  HapticFeedback.lightImpact();
                  final manager = ref.read(connectorManagerProvider);
                  final messenger = ScaffoldMessenger.of(context);
                  if (!widget.embeddedInShell) Navigator.pop(context);
                  final count = await manager.syncAll(
                    force: true,
                    forceSignedDetail: true,
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(manager.lastIssue ?? '已强制重拉订单详情（$count 条）'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
              _hairline(context),
              _SettingsTile(
                icon: Icons.settings_backup_restore_rounded,
                title: '恢复已删除的包裹',
                subtitle: '清空删除黑名单并重新同步',
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  final store = PlatformAuthStore();
                  final removed = store.getBlacklist().length;
                  final manager = ref.read(connectorManagerProvider);
                  final messenger = ScaffoldMessenger.of(context);
                  final navigator = Navigator.of(context);

                  if (removed == 0) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('没有已删除的包裹记录'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }

                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('确认恢复已删除的包裹？'),
                      content: Text(
                        '将清空 $removed 条删除记录并重新同步。此前删除的非快递记录也会一并拉回。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('确认恢复'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !mounted) return;

                  store.clearBlacklist();
                  if (!widget.embeddedInShell) navigator.pop();
                  final count = await manager.syncAll();
                  messenger.showSnackBar(
                    SnackBar(
                      content:
                          Text(manager.lastIssue ?? '已清空删除记录并重新同步（处理 $count 条）'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
              if (kDebugMode) ...[
                _hairline(context),
                _SettingsTile(
                  icon: Icons.bug_report_outlined,
                  title: '后台同步测试工具',
                  subtitle: '调试后台同步与到件通知',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const BackgroundSyncTestScreen(),
                      ),
                    );
                  },
                ),
              ],
              _hairline(context),
              _SettingsTile(
                icon: Icons.cleaning_services_outlined,
                title: '清空所有包裹数据',
                subtitle: '清理本地电商与散件包裹（保留账号绑定）',
                destructive: true,
                onTap: () async {
                  HapticFeedback.mediumImpact();
                  final messenger = ScaffoldMessenger.of(context);
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('确认清空所有数据？'),
                      content: const Text(
                        '此操作将删除所有本地存储的待取与历史包裹，平台绑定关系将保留。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: FilledButton.styleFrom(
                            backgroundColor: ArchiveDesign.constructivistRed,
                          ),
                          child: const Text('确认清空'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true && mounted) {
                    ref.read(packageListProvider.notifier).clearAll();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('已清空所有包裹数据')),
                    );
                  }
                },
              ),
            ],
          ),
        ),

        // ── S-06: 关于「聚合」──────────────────────────────
        ArchiveSettingsCard(
          code: 'S-06',
          title: '关于「聚合」',
          child: Text(
            '纯本地运行、零自建服务端、免 Root 的全渠道快递与取件码整合客户端。\n'
            '凭证经 Android Keystore (AES-GCM) 硬件加密存储，仅保留于本机。',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: ArchiveDesign.mutedOf(context),
            ),
          ),
        ),
      ],
    );

    if (widget.embeddedInShell) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ArchiveBackdrop(),
            bodyContent,
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: ArchiveDesign.bgOf(context),
      appBar: AppBar(
        title: const Text(
          '设置与平台绑定',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        backgroundColor: ArchiveDesign.surfaceOf(context),
        foregroundColor: ArchiveDesign.inkOf(context),
        elevation: 0,
      ),
      body: bodyContent,
    );
  }

  Widget _hairline(BuildContext context) => Divider(
        height: 1,
        thickness: 0.5,
        color: ArchiveDesign.hairlineOf(context),
      );

  Widget _buildPlatformRow(String platform) {
    final displayName = platformDisplayName(platform);
    final subtitle = platformSubtitle(platform);
    final icon = platformIcon(platform);
    final brandColor = platformBrandColor(platform);
    final isBound = _authStore.isBound(platform);
    final authStatus = ref.watch(platformAuthStatusProvider(platform));
    final isExpired = authStatus == PlatformAuthStatus.needsRelogin;
    final isSyncFailed = authStatus == PlatformAuthStatus.syncFailed;
    final boundTime = _authStore.getBoundTime(platform);
    final scheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: brandColor.withValues(alpha: 0.12),
            borderRadius: ArchiveDesign.panelRadiusAll,
            border: Border.all(
              color: brandColor.withValues(alpha: 0.25),
              width: 0.6,
            ),
          ),
          child: Icon(icon, color: brandColor, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    displayName,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(
                    label: isExpired
                        ? '已失效'
                        : (isSyncFailed
                            ? '同步失败'
                            : (isBound ? '已绑定' : '未绑定')),
                    active: isBound && !isExpired && !isSyncFailed,
                    warning: isExpired || isSyncFailed,
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                isExpired
                    ? '登录已失效，请点击重新授权'
                    : (isSyncFailed
                        ? '最近同步失败，登录仍有效，可下拉重试'
                        : (isBound && boundTime != null
                            ? '已于 ${boundTime.month}月${boundTime.day}日 授权绑定'
                            : subtitle)),
                style: TextStyle(
                  fontSize: 11.5,
                  color: isExpired
                      ? ArchiveDesign.constructivistRed
                      : ArchiveDesign.mutedOf(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _buildPlatformAction(
          platform: platform,
          displayName: displayName,
          brandColor: brandColor,
          isBound: isBound,
          isExpired: isExpired,
        ),
      ],
    );
  }

  Widget _buildPlatformAction({
    required String platform,
    required String displayName,
    required Color brandColor,
    required bool isBound,
    required bool isExpired,
  }) {
    if (!isBound) {
      return OutlinedButton(
        onPressed: () {
          HapticFeedback.lightImpact();
          _openLogin(
            platform: platform,
            displayName: displayName,
            brandColor: brandColor,
          );
        },
        style: OutlinedButton.styleFrom(
          foregroundColor: brandColor,
          side: BorderSide(color: brandColor.withValues(alpha: 0.5)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: ArchiveDesign.panelRadiusAll,
          ),
        ),
        child: const Text(
          '去登录',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      );
    }

    return PopupMenuButton<String>(
      onSelected: (val) => _onPlatformActionSelected(
        val,
        platform: platform,
        displayName: displayName,
        brandColor: brandColor,
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'relogin',
          child: Text(isExpired ? '重新授权' : '重新登录'),
        ),
        const PopupMenuItem(
          value: 'unbind',
          child: Text(
            '解除绑定',
            style: TextStyle(color: ArchiveDesign.constructivistRed),
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: ArchiveDesign.sunkenOf(context),
          borderRadius: ArchiveDesign.panelRadiusAll,
          border: Border.all(
            color: isExpired
                ? ArchiveDesign.constructivistRed
                : ArchiveDesign.hairlineOf(context),
            width: 0.7,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isExpired ? '重新授权' : '管理',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isExpired
                    ? ArchiveDesign.constructivistRed
                    : ArchiveDesign.inkOf(context),
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 16,
              color: isExpired
                  ? ArchiveDesign.constructivistRed
                  : ArchiveDesign.inkOf(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onPlatformActionSelected(
    String val, {
    required String platform,
    required String displayName,
    required Color brandColor,
  }) async {
    if (val == 'relogin') {
      await _openLogin(
        platform: platform,
        displayName: displayName,
        brandColor: brandColor,
      );
    } else if (val == 'unbind') {
      await _authStore.unbind(platform);
      if (!mounted) return;
      ref.invalidate(platformAuthStatusProvider);
      unawaited(ref.read(keepAliveControllerProvider.notifier).refresh());
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已解除 $displayName 绑定')),
      );
    }
  }

  Future<void> _openLogin({
    required String platform,
    required String displayName,
    required Color brandColor,
  }) async {
    if (platform.toLowerCase() == 'pdd') {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('拼多多账号互踢提醒'),
          content: const Text(
            '由于拼多多服务端单端互斥限制，在此处登录拼多多账号会导致手机上的官方拼多多 App 被顶下线。\n\n'
            '如果你平时继续使用官方拼多多 App，建议取消绑定，改用「本地通知栏/短信监听」捕获取件码，并直接跳转官方 App 出示身份码。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消（推荐）'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: ArchiveDesign.constructivistRed,
              ),
              child: const Text('仍要登录'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    await openPlatformLogin(
      context,
      ref,
      platform: platform,
      displayName: displayName,
      brandColor: brandColor,
    );
    if (mounted) setState(() {});
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? ArchiveDesign.constructivistRed
        : ArchiveDesign.inkOf(context);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 19, color: color),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 11.5,
          color: ArchiveDesign.mutedOf(context),
        ),
      ),
      trailing: destructive
          ? null
          : Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: ArchiveDesign.mutedOf(context),
            ),
      onTap: onTap,
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    this.active = false,
    this.warning = false,
  });

  final String label;
  final bool active;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final fg = warning
        ? ArchiveDesign.constructivistRed
        : (active
            ? const Color(0xFF216843)
            : ArchiveDesign.mutedOf(context));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.11),
        borderRadius: ArchiveDesign.chipRadiusAll,
        border: Border.all(color: fg.withValues(alpha: 0.28), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _ArchiveSegment extends StatelessWidget {
  const _ArchiveSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: ArchiveDesign.panelRadiusAll,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? scheme.onSurface : ArchiveDesign.sunkenOf(context),
          borderRadius: ArchiveDesign.panelRadiusAll,
          border: Border.all(
            color:
                selected ? scheme.onSurface : ArchiveDesign.hairlineOf(context),
            width: 0.7,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? scheme.surface : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
