/// 身份码中心页（Tab 03 / IDENTITY CODE）
///
/// - 淘宝 / 菜鸟身份码：默认「内置页面直开」，复用已加密本地会话且自动同步最新令牌，避免重复登录；
/// - 拼多多身份码：默认「直跳官方 App」，彻底避免与手机端官方拼多多抢账号互踢；
/// - 全部平台均支持独立切换打开方式与热更新编辑 H5 / Deep Link。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/identity_code.dart';
import '../../../platform/storage/platform_auth_store.dart';
import '../../archive/archive_design.dart';
import '../../providers/identity_code_provider.dart';
import '../../providers/platform_auth_status_provider.dart';
import 'identity_code_launcher.dart';

class IdentityCodeScreen extends ConsumerWidget {
  const IdentityCodeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(identityCodeConfigProvider);
    final authStore = PlatformAuthStore();
    final pad = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ArchiveBackdrop(),
          CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  pad.top + 16,
                  20,
                  ArchiveDesign.dockClearance + pad.bottom,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    ArchiveMasthead(
                      title: '身份码',
                      code: '03 / IDENTITY CODE',
                      trailing: _ArchiveHeaderAction(
                        icon: Icons.restore_rounded,
                        tooltip: '重置全部默认路由与打开方式',
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await ref
                              .read(identityCodeConfigProvider.notifier)
                              .resetAll();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已恢复默认配置（淘宝/菜鸟内置直开，拼多多直跳官方 App）'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 18),

                    const ArchiveSection(
                      title: '驿站动态身份码',
                      code: '01 / QUICK PASS',
                      subtitle: '各平台独立配置打开方式：淘宝/菜鸟默认免登直开，拼多多默认直跳官方 App',
                    ),
                    const SizedBox(height: 12),

                    for (final type in IdentityCodeType.values) ...[
                      _IdentityCodeCard(
                        type: type,
                        route: config.routeFor(type),
                        openMode: config.openModeFor(type),
                        isBound: authStore.isBound(type.authPlatformId),
                        authStatus: ref.watch(
                          platformAuthStatusProvider(type.authPlatformId),
                        ),
                        onOpenPrimary: () =>
                            IdentityCodeLauncher.open(context, ref, type),
                        onOpenSecondary: () => IdentityCodeLauncher.open(
                          context,
                          ref,
                          type,
                          forceDeepLink: config.openModeFor(type) ==
                              IdentityOpenMode.webViewFirst,
                          forceWebView: config.openModeFor(type) ==
                              IdentityOpenMode.deepLinkDirect,
                        ),
                        onChangeMode: (mode) {
                          HapticFeedback.selectionClick();
                          ref
                              .read(identityCodeConfigProvider.notifier)
                              .setOpenModeFor(type, mode);
                        },
                        onEditRoute: () => _showEditRouteSheet(
                          context,
                          ref,
                          config.routeFor(type),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    const SizedBox(height: 4),

                    // 独立「拼多多账号互踢特别说明」卡片
                    ArchiveRegistration(
                      color: ArchiveDesign.constructivistRed
                          .withValues(alpha: 0.6),
                      child: ArchiveSettingsCard(
                        code: 'PDD NOTE',
                        title: '拼多多账号互踢特别说明',
                        child: Text(
                          '• 互踢原因：拼多多服务端对手机官方 App 与网页端实行单端互斥登录。只要在本应用内登录拼多多账号，手机上的官方拼多多 App 就会被踢下线（反之亦然）。\n'
                          '• 当前策略：本应用已移除拼多多内置商城，拼多多入口与多多驿站身份码默认直接跳转官方 App，不占用手机端账号。\n'
                          '• 推荐用法：日常使用官方拼多多 App 时，请勿在设置页绑定拼多多账号；只需开启「设置 → S-02 本地通知栏/短信监听」，即可零互踢自动汇总拼多多与多多驿站取件码。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.55,
                            color: ArchiveDesign.mutedOf(context),
                          ),
                        ),
                      ),
                    ),

                    ArchiveSettingsCard(
                      code: 'TB / CN',
                      title: '淘宝 / 菜鸟免登与路由说明',
                      child: Text(
                        '• 已修复前端 MTOP 令牌权限与会话自动同步：在设置页绑定淘宝（或在身份码页首次登录）后，再次点击淘宝 / 菜鸟身份码将自动复用登录态，无需每次重登。\n'
                        '• 若平台路由改版，可点击卡片右侧铅笔图标热更新 H5 地址或 Deep Link，无需重新打包 APK。',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.55,
                          color: ArchiveDesign.mutedOf(context),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _showEditRouteSheet(
    BuildContext context,
    WidgetRef ref,
    IdentityCodeRouteConfig route,
  ) async {
    final h5Ctrl = TextEditingController(text: route.h5Url);
    final fallbackCtrl = TextEditingController(text: route.fallbackH5Url);
    final dlCtrl = TextEditingController(text: route.deepLink);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ArchiveDesign.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.viewInsetsOf(ctx).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ArchiveSection(
              title: '编辑 ${route.type.displayName} 入口',
              code: route.type.archiveCode,
              subtitle: '仅允许 https:// 网页链接与白名单官方 App Deep Link',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: h5Ctrl,
              decoration: const InputDecoration(
                labelText: '主 H5 链接（需 https:// 开头）',
                isDense: true,
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: fallbackCtrl,
              decoration: const InputDecoration(
                labelText: '备用 H5 链接（可选，需 https:// 开头）',
                isDense: true,
              ),
              maxLines: 1,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: dlCtrl,
              decoration: const InputDecoration(
                labelText: '官方 App Deep Link（如 cainiao:// / pinduoduo://）',
                isDense: true,
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () async {
                    await ref
                        .read(identityCodeConfigProvider.notifier)
                        .resetRoute(route.type);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('恢复默认'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    final h5 = h5Ctrl.text.trim();
                    final fb = fallbackCtrl.text.trim();
                    final dl = dlCtrl.text.trim();
                    if (!IdentityCodeDefaults.isValidH5Url(h5)) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('主 H5 链接必须为有效的 https:// 地址')),
                      );
                      return;
                    }
                    if (fb.isNotEmpty && !IdentityCodeDefaults.isValidH5Url(fb)) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('备用 H5 链接必须为有效的 https:// 地址')),
                      );
                      return;
                    }
                    if (!IdentityCodeDefaults.isAllowedDeepLink(dl)) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Deep Link 协议不在安全白名单内（仅限 taobao / cainiao / pinduoduo / https）'),
                        ),
                      );
                      return;
                    }
                    await ref
                        .read(identityCodeConfigProvider.notifier)
                        .saveRoute(
                          route.copyWith(
                            h5Url: h5,
                            fallbackH5Url: fb,
                            deepLink: dl,
                          ),
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('保存配置'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _IdentityCodeCard extends StatelessWidget {
  const _IdentityCodeCard({
    required this.type,
    required this.route,
    required this.openMode,
    required this.isBound,
    required this.authStatus,
    required this.onOpenPrimary,
    required this.onOpenSecondary,
    required this.onChangeMode,
    required this.onEditRoute,
  });

  final IdentityCodeType type;
  final IdentityCodeRouteConfig route;
  final IdentityOpenMode openMode;
  final bool isBound;
  final PlatformAuthStatus authStatus;
  final VoidCallback onOpenPrimary;
  final VoidCallback onOpenSecondary;
  final ValueChanged<IdentityOpenMode> onChangeMode;
  final VoidCallback onEditRoute;

  Color get _brandAccent {
    switch (type) {
      case IdentityCodeType.taobao:
        return const Color(0xFFFF5000);
      case IdentityCodeType.cainiao:
        return const Color(0xFF0A66C2);
      case IdentityCodeType.pinduoduo:
        return ArchiveDesign.constructivistRed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDirectApp = openMode == IdentityOpenMode.deepLinkDirect;
    final statusText = isDirectApp
        ? '直跳官方 App（免互踢）'
        : (isBound && authStatus != PlatformAuthStatus.needsRelogin
            ? '本地会话就绪'
            : (authStatus == PlatformAuthStatus.needsRelogin
                ? '登录态需更新'
                : '首次打开后自动记住'));

    return ArchiveRegistration(
      child: Container(
        decoration: BoxDecoration(
          color: ArchiveDesign.surfaceOf(context),
          borderRadius: ArchiveDesign.panelRadiusAll,
          border: Border.all(
            color: ArchiveDesign.hairlineOf(context),
            width: 0.6,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 4, height: 18, color: _brandAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type.displayName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        ArchiveCode('${type.archiveCode} · ${type.stationLabel}'),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: ArchiveDesign.sunkenOf(context),
                      borderRadius: ArchiveDesign.chipRadiusAll,
                      border: Border.all(
                        color: ArchiveDesign.hairlineOf(context),
                        width: 0.5,
                      ),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: ArchiveDesign.mutedOf(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 独立打开方式切换（每平台可单独选择内置直开或直跳官方）
              Row(
                children: [
                  for (final mode in IdentityOpenMode.values) ...[
                    if (mode != IdentityOpenMode.values.first)
                      const SizedBox(width: 6),
                    Expanded(
                      child: InkWell(
                        onTap: () => onChangeMode(mode),
                        borderRadius: ArchiveDesign.chipRadiusAll,
                        child: Container(
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: openMode == mode
                                ? scheme.onSurface
                                : ArchiveDesign.sunkenOf(context),
                            borderRadius: ArchiveDesign.chipRadiusAll,
                            border: Border.all(
                              color: openMode == mode
                                  ? scheme.onSurface
                                  : ArchiveDesign.hairlineOf(context),
                              width: 0.6,
                            ),
                          ),
                          child: Text(
                            mode.label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: openMode == mode
                                  ? scheme.surface
                                  : ArchiveDesign.mutedOf(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onOpenPrimary();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.onSurface,
                        foregroundColor: scheme.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: ArchiveDesign.panelRadiusAll,
                        ),
                        minimumSize: const Size(0, 42),
                      ),
                      icon: Icon(
                        isDirectApp
                            ? Icons.open_in_new_rounded
                            : Icons.qr_code_2_rounded,
                        size: 18,
                      ),
                      label: Text(
                        isDirectApp ? '跳官方出示身份码' : '出示身份码',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onOpenSecondary();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        side: BorderSide(
                          color: ArchiveDesign.hairlineOf(context),
                          width: 0.8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: ArchiveDesign.panelRadiusAll,
                        ),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        isDirectApp ? '内置打开' : '跳官方App',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: '编辑入口链接',
                    onPressed: onEditRoute,
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: ArchiveDesign.mutedOf(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArchiveHeaderAction extends StatelessWidget {
  const _ArchiveHeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: ArchiveDesign.surfaceOf(context).withValues(alpha: 0.9),
            shape: BoxShape.circle,
            border: Border.all(
              color: ArchiveDesign.hairlineOf(context),
              width: 0.7,
            ),
          ),
          child: Icon(icon, size: 19, color: ArchiveDesign.inkOf(context)),
        ),
      ),
    );
  }
}
