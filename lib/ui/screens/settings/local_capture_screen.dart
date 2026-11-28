/// 免 Root 本地短信与系统通知栏取件码监听、自定义正则规则与即时解析页
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/parser/local_pickup_parser.dart';
import '../../archive/archive_design.dart';
import '../../providers/local_capture_provider.dart';

class LocalCaptureScreen extends ConsumerStatefulWidget {
  const LocalCaptureScreen({super.key});

  @override
  ConsumerState<LocalCaptureScreen> createState() => _LocalCaptureScreenState();
}

class _LocalCaptureScreenState extends ConsumerState<LocalCaptureScreen>
    with WidgetsBindingObserver {
  final _testTextCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(localCaptureProvider.notifier).refreshPermissions();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _testTextCtrl.dispose();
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
    final capture = ref.watch(localCaptureProvider);
    final notifier = ref.read(localCaptureProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: ArchiveDesign.bgOf(context),
      appBar: AppBar(
        backgroundColor: ArchiveDesign.surfaceOf(context),
        foregroundColor: ArchiveDesign.inkOf(context),
        elevation: 0,
        title: const Text(
          '本地取件码识别（免 Root）',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
        children: [
          // 监听开关与权限
          ArchiveSettingsCard(
            code: 'L-01',
            title: '顺丰 / 丰巢 / 散件自动捕获',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '全程本地正则计算，不联网、不上传任何短信或通知正文；仅提取包含快递/取件关键字的内容。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: ArchiveDesign.mutedOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '本地短信监听',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    capture.smsPermissionGranted
                        ? '已获得短信读取权限，自动提取顺丰签收码、丰巢码、菜鸟/多多/兔喜驿站码'
                        : '按需申请系统短信权限（不开启不影响电商同步）',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: capture.smsEnabled,
                  onChanged: (v) async {
                    final ok = await notifier.setSmsEnabled(v);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('未授予短信读取权限，无法开启短信监听'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '系统通知栏监听',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    capture.notificationListenerEnabled
                        ? '通知使用权已生效，捕获顺丰/丰巢/微信服务号/电商通知中的取件码'
                        : '需在系统「通知使用权」页面勾选“聚合取件通知识别”',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: capture.notifEnabled,
                  onChanged: (v) => notifier.setNotificationEnabled(v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: capture.scanning
                            ? null
                            : () async {
                                HapticFeedback.lightImpact();
                                final count =
                                    await notifier.scanRecentSms(days: 7);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        count > 0
                                            ? '已从近 7 天短信中本地解析并聚合 $count 条取件码'
                                            : '近 7 天短信中未发现新的未处理取件码',
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: ArchiveDesign.panelRadiusAll,
                          ),
                        ),
                        icon: capture.scanning
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.manage_search_rounded, size: 17),
                        label: const Text('扫描近7天短信'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => notifier.openNotificationSettings(),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: ArchiveDesign.panelRadiusAll,
                        ),
                      ),
                      icon: const Icon(Icons.notifications_active_outlined,
                          size: 16),
                      label: const Text('通知授权'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 粘贴文本快速解析与测试
          ArchiveSettingsCard(
            code: 'L-02',
            title: '粘贴短信 / 通知即时解析',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _testTextCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText:
                        '粘贴顺丰、丰巢、菜鸟、多多驿站或兔喜取件文案，立即测试并写入首页/单号查件',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final text = _testTextCtrl.text.trim();
                      if (text.isEmpty) return;
                      HapticFeedback.lightImpact();
                      final outcome = await notifier.ingestRawText(text);
                      if (outcome.matched) _testTextCtrl.clear();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(outcome.summary),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.onSurface,
                      foregroundColor: scheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: ArchiveDesign.panelRadiusAll,
                      ),
                    ),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: const Text('解析并聚合'),
                  ),
                ),
              ],
            ),
          ),

          // 自定义正则规则
          ArchiveSettingsCard(
            code: 'L-03',
            title: '自定义正则规则（地方小驿站适配）',
            trailing: TextButton.icon(
              onPressed: () => _showAddRuleDialog(context),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('新增规则', style: TextStyle(fontSize: 12.5)),
            ),
            child: capture.customRules.isEmpty
                ? Text(
                    '已内置覆盖顺丰签收码、丰巢智能柜、菜鸟驿站、多多驿站、兔喜生活、妈妈驿站、近邻宝、速递易、京东便民柜。\n如遇特殊地方驿站文案，可点击右上角新增自定义正则表达式。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: ArchiveDesign.mutedOf(context),
                    ),
                  )
                : Column(
                    children: [
                      for (final rule in capture.customRules)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${rule.name} [${rule.sourceTag}]',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '关键词: ${rule.keyword.isEmpty ? "不限" : rule.keyword} · 正则: ${rule.codePattern}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch.adaptive(
                                value: rule.enabled,
                                onChanged: (v) =>
                                    notifier.toggleCustomRule(rule.id, v),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () =>
                                    notifier.deleteCustomRule(rule.id),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),

          // 最近本地提取记录
          ArchiveSettingsCard(
            code: 'L-04',
            title: '近期本地提取记录 (${capture.records.length})',
            child: capture.records.isEmpty
                ? Text(
                    '暂无本地捕获记录。开启监听、扫描短信或粘贴取件文案后会在此展示。',
                    style: TextStyle(
                      fontSize: 12,
                      color: ArchiveDesign.mutedOf(context),
                    ),
                  )
                : Column(
                    children: [
                      for (final r in capture.records.take(15)) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              ArchiveCode(r.sourceTag, inverse: true),
                              const SizedBox(width: 8),
                              Text(
                                r.pickupCode,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  r.stationName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: ArchiveDesign.mutedOf(context),
                                  ),
                                ),
                              ),
                              ArchiveCode(r.channel.label),
                            ],
                          ),
                        ),
                        if (r != capture.records.take(15).last)
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            color: ArchiveDesign.hairlineOf(context),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddRuleDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final kwCtrl = TextEditingController();
    final codeRegCtrl = TextEditingController(text: r'取件码[为是:：\s]*([A-Za-z0-9\-]{3,12})');
    final stationRegCtrl = TextEditingController();
    final tagCtrl = TextEditingController(text: '地方驿站');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ArchiveDesign.surfaceOf(ctx),
        shape: RoundedRectangleBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
        ),
        title: const Text('新增自定义提取规则'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '规则名称（必填）', isDense: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: tagCtrl,
                decoration: const InputDecoration(labelText: '来源标签（如：小区代收）', isDense: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: kwCtrl,
                decoration: const InputDecoration(labelText: '匹配关键词（可选，如驿站名）', isDense: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: codeRegCtrl,
                decoration: const InputDecoration(
                  labelText: '取件码正则（第 1 捕获组为取件码）',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: stationRegCtrl,
                decoration: const InputDecoration(
                  labelText: '驿站名正则（可选）',
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty ||
                  codeRegCtrl.text.trim().isEmpty) {
                return;
              }
              // 校验正则合法性
              try {
                RegExp(codeRegCtrl.text.trim());
                if (stationRegCtrl.text.trim().isNotEmpty) {
                  RegExp(stationRegCtrl.text.trim());
                }
              } catch (_) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('正则表达式语法有误，请检查')),
                  );
                }
                return;
              }
              await ref.read(localCaptureProvider.notifier).addCustomRule(
                    CustomPickupRule(
                      id: 'R_${DateTime.now().millisecondsSinceEpoch}',
                      name: nameCtrl.text.trim(),
                      keyword: kwCtrl.text.trim(),
                      codePattern: codeRegCtrl.text.trim(),
                      stationPattern: stationRegCtrl.text.trim(),
                      sourceTag: tagCtrl.text.trim().isEmpty
                          ? '自定义'
                          : tagCtrl.text.trim(),
                    ),
                  );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('保存规则'),
          ),
        ],
      ),
    );
  }
}
