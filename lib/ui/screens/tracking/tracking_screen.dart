/// 独立「单号查件」栏目（Tab 02 / WAYBILL TRACKER）
///
/// 独立 Hive 存储集合，不与电商自动同步列表混杂；
/// 支持粘贴单号、自动识别承运商、自定义备注、菜鸟/公开轨迹查询、
/// 本地短信/通知库自动补码、手动录码/粘贴短信补码、
/// 以及按驿站自动/手工关联身份码并一键出示。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/identity_code.dart';
import '../../../core/models/manual_tracking.dart';
import '../../../core/models/package.dart';
import '../../../core/models/package_status.dart';
import '../../archive/archive_design.dart';
import '../../components/status_pill.dart';
import '../../providers/local_capture_provider.dart';
import '../../providers/manual_tracking_provider.dart';
import '../home/widgets/tracking_timeline_sheet.dart';
import '../identity_code/identity_code_launcher.dart';
import 'jd_waybill_web_screen.dart';

class TrackingScreen extends ConsumerStatefulWidget {
  const TrackingScreen({super.key});

  @override
  ConsumerState<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends ConsumerState<TrackingScreen> {
  final _waybillCtrl = TextEditingController();
  final _remarkCtrl = TextEditingController();
  CourierType? _selectedCourier;
  bool _submitting = false;
  bool _refreshingAll = false;
  bool _showCompleted = false;

  @override
  void dispose() {
    _waybillCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text?.trim() ?? '';
    if (raw.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('剪贴板为空'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    // 自动从剪贴板文本中抽取最像运单号的字母数字串
    final match = RegExp(r'[A-Za-z]{0,3}\d{9,18}').firstMatch(raw);
    final candidate = match?.group(0)?.toUpperCase() ?? raw;
    setState(() {
      _waybillCtrl.text = candidate;
    });
    HapticFeedback.selectionClick();
  }

  Future<void> _submitTracking() async {
    final tn = _waybillCtrl.text.replaceAll(RegExp(r'\s+'), '').trim();
    if (tn.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请输入完整的快递运单号（至少 6 位）'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      final item = await ref.read(manualTrackingProvider.notifier).addTracking(
            trackingNumber: tn,
            remark: _remarkCtrl.text.trim(),
            courierOverride: _selectedCourier,
          );
      _waybillCtrl.clear();
      _remarkCtrl.clear();
      _selectedCourier = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              item.pickupCode.isNotEmpty
                  ? '已添加并获取取件码 ${item.pickupCode}（${item.sourceHint}）'
                  : (item.parsedTimeline.isNotEmpty
                      ? '已查到 ${item.effectiveCourier.displayName} ${item.parsedTimeline.length} 条物流轨迹（${item.sourceHint}）'
                      : '已保存 ${item.effectiveCourier.displayName} 单号（${item.sourceHint}）'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _refreshAll() async {
    if (_refreshingAll) return;
    HapticFeedback.lightImpact();
    setState(() => _refreshingAll = true);
    try {
      await ref.read(manualTrackingProvider.notifier).refreshAllActive();
    } finally {
      if (mounted) setState(() => _refreshingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(manualTrackingProvider);
    final notifier = ref.read(manualTrackingProvider.notifier);
    final activeItems = items.where((e) => !e.isCompleted).toList();
    final completedItems = items.where((e) => e.isCompleted).toList();
    final detectedCourier = courierFromTrackingNumber(_waybillCtrl.text);
    final pad = MediaQuery.paddingOf(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ArchiveBackdrop(),
          RefreshIndicator(
            color: scheme.onSurface,
            backgroundColor: ArchiveDesign.surfaceOf(context),
            onRefresh: _refreshAll,
            child: CustomScrollView(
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
                        title: '单号查件',
                        code: '02 / WAYBILL TRACKER',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _RoundAction(
                              icon: Icons.sms_outlined,
                              tooltip: '粘贴取件短信快速解析',
                              onPressed: () => _showQuickSmsParseDialog(context),
                            ),
                            const SizedBox(width: 8),
                            _RoundAction(
                              icon: Icons.sync_rounded,
                              tooltip: '刷新全部单号',
                              spinning: _refreshingAll,
                              onPressed: _refreshAll,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 添加单号档案卡片
                      ArchiveRegistration(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: ArchiveDesign.surfaceOf(context),
                            borderRadius: ArchiveDesign.panelRadiusAll,
                            border: Border.all(
                              color: ArchiveDesign.hairlineOf(context),
                              width: 0.6,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const ArchiveCode('NEW ENTRY', inverse: true),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: () => _showCourierPickerSheet(
                                      context,
                                      current: _selectedCourier,
                                      onSelected: (picked) {
                                        setState(() {
                                          _selectedCourier = picked;
                                        });
                                      },
                                    ),
                                    borderRadius: ArchiveDesign.chipRadiusAll,
                                    child: ArchiveCode(
                                      _selectedCourier != null
                                          ? '指定：${_selectedCourier!.displayName} ▾'
                                          : (_waybillCtrl.text.trim().length >= 4 &&
                                                  detectedCourier !=
                                                      CourierType.other
                                              ? '识别：${detectedCourier.displayName} ▾'
                                              : '自动识别快递 ▾'),
                                      accent: _selectedCourier != null,
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton.icon(
                                    onPressed: _pasteFromClipboard,
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    icon: const Icon(
                                      Icons.content_paste_rounded,
                                      size: 14,
                                    ),
                                    label: const Text(
                                      '粘贴单号',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _waybillCtrl,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => _submitTracking(),
                                textInputAction: TextInputAction.search,
                                decoration: InputDecoration(
                                  hintText: '输入或粘贴快递单号（顺丰 / 菜鸟 / 散件）',
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 11,
                                  ),
                                  suffixIcon: _waybillCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear, size: 16),
                                          onPressed: () {
                                            _waybillCtrl.clear();
                                            setState(() {});
                                          },
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _remarkCtrl,
                                      decoration: const InputDecoration(
                                        hintText: '备注名称（如：闲鱼配件、朋友寄件）',
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  FilledButton(
                                    onPressed: _submitting ? null : _submitTracking,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: scheme.onSurface,
                                      foregroundColor: scheme.surface,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: ArchiveDesign.panelRadiusAll,
                                      ),
                                      minimumSize: const Size(82, 42),
                                    ),
                                    child: _submitting
                                        ? SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: scheme.surface,
                                            ),
                                          )
                                        : const Text(
                                            '查件',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 22),

                      ArchiveSection(
                        title: '追踪中 (${activeItems.length})',
                        code: '01 / ACTIVE WAYBILLS',
                        subtitle: '独立本地存储，支持自动匹配菜鸟/本地短信取件码与驿站身份码联动',
                      ),
                      const SizedBox(height: 12),

                      if (activeItems.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 30,
                          ),
                          decoration: BoxDecoration(
                            color: ArchiveDesign.surfaceOf(context),
                            borderRadius: ArchiveDesign.panelRadiusAll,
                            border: Border.all(
                              color: ArchiveDesign.hairlineOf(context),
                              width: 0.6,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.qr_code_scanner_rounded,
                                size: 36,
                                color: ArchiveDesign.mutedOf(context),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '暂无独立单号记录',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '闲鱼、小红书、亲友寄件或顺丰散件可直接在此录入单号，\n自动查询轨迹、回填取件码并一键出示对应驿站身份码',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  color: ArchiveDesign.mutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final item in activeItems) ...[
                          _TrackingCard(
                            item: item,
                            refreshing: notifier.isRefreshing(item.id),
                            onRefresh: () => notifier.refreshItem(item.id),
                            onSwitchCourier: () => _showCourierPickerSheet(
                              context,
                              current:
                                  item.courierManuallySet ? item.courier : null,
                              onSelected: (picked) async {
                                await notifier.setCourierAndRefresh(
                                  item.id,
                                  picked,
                                );
                              },
                            ),
                            onTapTimeline: () => TrackingTimelineSheet.show(
                              context,
                              item.toTimelinePackage(),
                            ),
                            onShowIdentityCode: (type) =>
                                IdentityCodeLauncher.open(context, ref, type),
                            onSelectIdentityType: () =>
                                _showBindIdentityDialog(context, item),
                            onEditCodeOrSms: () =>
                                _showEditOrSmsBackfillSheet(context, item),
                            onTogglePickedUp: () =>
                                notifier.togglePickedUp(item.id),
                            onDelete: () => notifier.deleteItem(item.id),
                          ),
                          const SizedBox(height: 12),
                        ],

                      if (completedItems.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        InkWell(
                          onTap: () =>
                              setState(() => _showCompleted = !_showCompleted),
                          borderRadius: ArchiveDesign.panelRadiusAll,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                ArchiveCode(
                                  '02 / ARCHIVED (${completedItems.length})',
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Divider(
                                    height: 1,
                                    thickness: 0.6,
                                    color: ArchiveDesign.hairlineOf(context),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _showCompleted ? '收起已取' : '展开已取',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: ArchiveDesign.mutedOf(context),
                                  ),
                                ),
                                Icon(
                                  _showCompleted
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 18,
                                  color: ArchiveDesign.mutedOf(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showCompleted) ...[
                          const SizedBox(height: 8),
                          for (final item in completedItems) ...[
                            _TrackingCard(
                              item: item,
                              refreshing: false,
                              onRefresh: () => notifier.refreshItem(item.id),
                              onSwitchCourier: () => _showCourierPickerSheet(
                                context,
                                current: item.courierManuallySet
                                    ? item.courier
                                    : null,
                                onSelected: (picked) async {
                                  await notifier.setCourierAndRefresh(
                                    item.id,
                                    picked,
                                  );
                                },
                              ),
                              onTapTimeline: () => TrackingTimelineSheet.show(
                                context,
                                item.toTimelinePackage(),
                              ),
                              onShowIdentityCode: (type) =>
                                  IdentityCodeLauncher.open(context, ref, type),
                              onSelectIdentityType: () =>
                                  _showBindIdentityDialog(context, item),
                              onEditCodeOrSms: () =>
                                  _showEditOrSmsBackfillSheet(context, item),
                              onTogglePickedUp: () =>
                                  notifier.togglePickedUp(item.id),
                              onDelete: () => notifier.deleteItem(item.id),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ],
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showQuickSmsParseDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ArchiveDesign.surfaceOf(ctx),
        shape: RoundedRectangleBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
        ),
        title: const Text('粘贴取件短信解析'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '支持顺丰签收码、丰巢快递柜、菜鸟驿站、多多驿站、兔喜等，自动提取取件码并智能补全已有单号或生成待取件卡片。',
              style: TextStyle(
                fontSize: 12,
                color: ArchiveDesign.mutedOf(ctx),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: '粘贴完整取件短信内容...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              final outcome = await ref
                  .read(localCaptureProvider.notifier)
                  .ingestRawText(text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(outcome.summary),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('立即解析'),
          ),
        ],
      ),
    );
  }

  Future<void> _showBindIdentityDialog(
    BuildContext context,
    ManualTrackingItem item,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ArchiveDesign.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ArchiveSection(
                title: '关联驿站身份码',
                code: 'IDENTITY BINDING',
                subtitle: '选择后点击该单号卡片上的「出示身份码」将直接拉起对应身份码',
              ),
              const SizedBox(height: 12),
              for (final type in IdentityCodeType.values)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    item.boundIdentityCode == type
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 18,
                  ),
                  title: Text(
                    type.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    type.stationLabel,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onTap: () async {
                    await ref
                        .read(manualTrackingProvider.notifier)
                        .setIdentityCodeBinding(item.id, type);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  item.boundIdentityCode == null
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 18,
                ),
                title: const Text('暂不关联'),
                onTap: () async {
                  await ref
                      .read(manualTrackingProvider.notifier)
                      .setIdentityCodeBinding(item.id, null);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditOrSmsBackfillSheet(
    BuildContext context,
    ManualTrackingItem item,
  ) async {
    final remarkCtrl = TextEditingController(text: item.remark);
    final codeCtrl = TextEditingController(text: item.pickupCode);
    final stationCtrl = TextEditingController(text: item.stationName);
    final smsCtrl = TextEditingController();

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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ArchiveSection(
                title: '补全取件码与备注',
                code: 'MANUAL / SMS BACKFILL',
                subtitle: '可手动填写取件码，或直接粘贴取件短信一键解析回填',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: smsCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: '粘贴取件短信一键解析（可选）',
                  hintText: '例：【丰巢】凭取件码 884210 取件...',
                  isDense: true,
                  suffixIcon: TextButton(
                    onPressed: () async {
                      final parsed = await ref
                          .read(manualTrackingProvider.notifier)
                          .backfillFromSmsText(item.id, smsCtrl.text.trim());
                      if (parsed != null) {
                        codeCtrl.text = parsed.pickupCode;
                        if (parsed.stationName.isNotEmpty) {
                          stationCtrl.text = parsed.stationName;
                        }
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                '已解析取件码：${parsed.pickupCode}',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    },
                    child: const Text('解析'),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: remarkCtrl,
                decoration: const InputDecoration(
                  labelText: '包裹备注名称',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(
                  labelText: '明文取件码 / 签收码',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: stationCtrl,
                decoration: const InputDecoration(
                  labelText: '驿站 / 快递柜名称',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      await ref
                          .read(manualTrackingProvider.notifier)
                          .updateManualFields(
                            item.id,
                            remark: remarkCtrl.text,
                            pickupCode: codeCtrl.text,
                            stationName: stationCtrl.text,
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('保存'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
  Future<void> _showCourierPickerSheet(
    BuildContext context, {
    required CourierType? current,
    required ValueChanged<CourierType?> onSelected,
  }) async {
    const selectable = <CourierType>[
      CourierType.sto,
      CourierType.zto,
      CourierType.yt,
      CourierType.yd,
      CourierType.jt,
      CourierType.sf,
      CourierType.jd,
      CourierType.ems,
      CourierType.db,
      CourierType.best,
    ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ArchiveDesign.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ArchiveSection(
                title: '选择快递公司',
                code: 'CARRIER OVERRIDE',
                subtitle: '默认按号段与在线库自动识别；如遇特殊号段可手动指定并立即重查',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('自动识别'),
                    selected: current == null,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      onSelected(null);
                    },
                  ),
                  for (final c in selectable)
                    ChoiceChip(
                      label: Text(c.displayName),
                      selected: current == c,
                      onSelected: (_) {
                        Navigator.pop(ctx);
                        onSelected(c);
                      },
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

class _TrackingCard extends StatelessWidget {
  const _TrackingCard({
    required this.item,
    required this.refreshing,
    required this.onRefresh,
    required this.onSwitchCourier,
    required this.onTapTimeline,
    required this.onShowIdentityCode,
    required this.onSelectIdentityType,
    required this.onEditCodeOrSms,
    required this.onTogglePickedUp,
    required this.onDelete,
  });

  final ManualTrackingItem item;
  final bool refreshing;
  final VoidCallback onRefresh;
  final VoidCallback onSwitchCourier;
  final VoidCallback onTapTimeline;
  final ValueChanged<IdentityCodeType> onShowIdentityCode;
  final VoidCallback onSelectIdentityType;
  final VoidCallback onEditCodeOrSms;
  final VoidCallback onTogglePickedUp;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasCode = item.pickupCode.trim().isNotEmpty;
    final boundId = item.boundIdentityCode;

    return Container(
      decoration: BoxDecoration(
        color: ArchiveDesign.surfaceOf(context),
        borderRadius: ArchiveDesign.panelRadiusAll,
        border: Border.all(
          color: item.status.isArrived && !item.isCompleted
              ? scheme.onSurface.withValues(alpha: 0.45)
              : ArchiveDesign.hairlineOf(context),
          width: item.status.isArrived && !item.isCompleted ? 1.0 : 0.6,
        ),
      ),
      child: InkWell(
        onTap: onTapTimeline,
        borderRadius: ArchiveDesign.panelRadiusAll,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 顶行：承运商（点击可切换） + 单号 + 状态
              Row(
                children: [
                  Tooltip(
                    message: '点击切换快递公司并重查',
                    child: InkWell(
                      onTap: onSwitchCourier,
                      borderRadius: ArchiveDesign.chipRadiusAll,
                      child: ArchiveCode(
                        '${item.effectiveCourier.shortName} ▾',
                        inverse: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(text: item.trackingNumber),
                        );
                        HapticFeedback.selectionClick();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('已复制运单号：${item.trackingNumber}'),
                            behavior: SnackBarBehavior.floating,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Text(
                        item.trackingNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ArchiveDesign.mutedOf(context),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  StatusPill(status: item.status),
                ],
              ),
              const SizedBox(height: 10),

              // 备注标题 + 来源提示
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  ArchiveCode(item.sourceHint),
                ],
              ),

              if (item.stationName.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 13.5,
                      color: ArchiveDesign.mutedOf(context),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        item.stationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: ArchiveDesign.mutedOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              if (item.latestDescription.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  item.latestDescription,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: ArchiveDesign.mutedOf(context),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // 明文取件码块
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: ArchiveDesign.sunkenOf(context),
                  borderRadius: ArchiveDesign.panelRadiusAll,
                  border: Border.all(
                    color: ArchiveDesign.hairlineOf(context),
                    width: 0.5,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: hasCode
                          ? InkWell(
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(text: item.pickupCode),
                                );
                                HapticFeedback.lightImpact();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('已复制取件码：${item.pickupCode}'),
                                    behavior: SnackBarBehavior.floating,
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                              child: Row(
                                children: [
                                  const ArchiveCode('取件码', accent: true),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      item.pickupCode,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.0,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : InkWell(
                              onTap: onEditCodeOrSms,
                              child: Text(
                                '暂无取件码 · 点击手工录码或粘贴短信补全',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: ArchiveDesign.mutedOf(context),
                                ),
                              ),
                            ),
                    ),
                    // 身份码一键直达联动按钮
                    if (boundId != null)
                      FilledButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          onShowIdentityCode(boundId);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.onSurface,
                          foregroundColor: scheme.surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 34),
                          shape: RoundedRectangleBorder(
                            borderRadius: ArchiveDesign.chipRadiusAll,
                          ),
                        ),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 15),
                        label: Text(
                          '出示${boundId.shortName}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: onSelectIdentityType,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.onSurface,
                          side: BorderSide(
                            color: ArchiveDesign.hairlineOf(context),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 34),
                          shape: RoundedRectangleBorder(
                            borderRadius: ArchiveDesign.chipRadiusAll,
                          ),
                        ),
                        icon: const Icon(Icons.link_rounded, size: 14),
                        label: const Text(
                          '关联身份码',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // 底部操作行
              Row(
                children: [
                  _CompactAction(
                    icon: refreshing
                        ? Icons.hourglass_top_rounded
                        : Icons.refresh_rounded,
                    label: refreshing ? '查询中' : '刷新',
                    onTap: refreshing ? null : onRefresh,
                  ),
                  const SizedBox(width: 12),
                  _CompactAction(
                    icon: Icons.edit_note_rounded,
                    label: '补码',
                    onTap: onEditCodeOrSms,
                  ),
                  const SizedBox(width: 12),
                  _CompactAction(
                    icon: Icons.open_in_browser_rounded,
                    label: item.effectiveCourier == CourierType.jd
                        ? '京东官查'
                        : (item.effectiveCourier == CourierType.sf
                            ? '顺丰官查'
                            : '网页查件'),
                    onTap: () => JdWaybillWebScreen.open(
                      context,
                      item.trackingNumber,
                      courier: item.effectiveCourier,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _CompactAction(
                    icon: Icons.qr_code_rounded,
                    label: boundId != null ? '切换码' : '绑码',
                    onTap: onSelectIdentityType,
                  ),
                  const Spacer(),
                  _CompactAction(
                    icon: item.isCompleted
                        ? Icons.undo_rounded
                        : Icons.check_circle_outline_rounded,
                    label: item.isCompleted ? '恢复' : '已取',
                    emphasize: !item.isCompleted,
                    onTap: onTogglePickedUp,
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: onDelete,
                    borderRadius: ArchiveDesign.chipRadiusAll,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: ArchiveDesign.mutedOf(context),
                      ),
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

class _CompactAction extends StatelessWidget {
  const _CompactAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.emphasize = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final fg = emphasize
        ? ArchiveDesign.constructivistRed
        : ArchiveDesign.mutedOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: ArchiveDesign.chipRadiusAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.spinning = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool spinning;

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
          child: spinning
              ? Padding(
                  padding: const EdgeInsets.all(11),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: ArchiveDesign.inkOf(context),
                  ),
                )
              : Icon(icon, size: 19, color: ArchiveDesign.inkOf(context)),
        ),
      ),
    );
  }
}
