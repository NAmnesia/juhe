/// 首页顶部档案式 Hero 仪表盘（带四角对位标 ArchiveRegistration）
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/hero_decision.dart';
import '../../../archive/archive_design.dart';
import '../../../components/glass_surface.dart';
import '../../../constants/app_constants.dart';
import '../../../providers/package_provider.dart';
import '../../../theme/glass_tokens.dart';
import '../../../theme/motion.dart';

class HeroStatsDashboard extends ConsumerWidget {
  const HeroStatsDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decision = ref.watch(heroDecisionProvider);
    if (decision.isEmpty) return const SizedBox.shrink();

    final lead = decision.lead;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final emotion = decision.heroEmotionState;
    final isUrgent = emotion == HeroEmotionState.urgent;
    final isNormal = emotion == HeroEmotionState.normal;

    final Color borderColor = isUrgent
        ? ArchiveDesign.constructivistRed.withValues(alpha: 0.55)
        : (isNormal
            ? scheme.onSurface.withValues(alpha: 0.35)
            : ArchiveDesign.hairlineOf(context));
    final double borderWidth = (isUrgent || isNormal) ? 1.0 : 0.65;
    final Color countColor = isUrgent
        ? ArchiveDesign.constructivistRed
        : scheme.onSurface;

    return ArchiveRegistration(
      color: isUrgent
          ? ArchiveDesign.constructivistRed.withValues(alpha: 0.7)
          : null,
      child: ContentSurface(
        padding: const EdgeInsets.all(AppSpacing.xl),
        borderRadius: GlassTokens.radiusAll,
        borderColor: borderColor,
        borderWidth: borderWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ArchiveCode('DISPATCH OVERVIEW'),
                const Spacer(),
                if (isUrgent)
                  const _UrgentChip()
                else if (isNormal)
                  const _NormalPickupChip(),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                _RollingNumber(
                  value: lead.count,
                  style: theme.textTheme.displaySmall!.copyWith(
                    color: countColor,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  lead.unit,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _statusLine(decision),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: ArchiveDesign.mutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _statusLine(HeroDecision decision) {
    final advice = decision.subtitle;
    if (advice != null && advice.isNotEmpty) return advice;

    final lead = decision.lead;
    if (decision.arrivedCount > 0) return '已送达取件点，点击卡片查看取件码或一键出示身份码';
    if (decision.deliveringCount > 0) return '快递员正在派送，留意来电或顺丰签收码';
    if (decision.transitCount > 0) return '包裹运送中，到站后会第一时间提醒';
    if (lead.count > 0) return '商家正在备货，发货后自动同步';
    return '';
  }
}

class _NormalPickupChip extends StatelessWidget {
  const _NormalPickupChip();

  @override
  Widget build(BuildContext context) {
    return const ArchiveCode('可取件', inverse: true);
  }
}

class _UrgentChip extends StatelessWidget {
  const _UrgentChip();

  @override
  Widget build(BuildContext context) {
    return const ArchiveCode('紧急', accent: true);
  }
}

class _RollingNumber extends StatelessWidget {
  final int value;
  final TextStyle style;

  const _RollingNumber({required this.value, required this.style});

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.emphasized);
    if (duration == Duration.zero) {
      return Text(value.toString(), style: style);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: duration,
      curve: Motion.standard,
      builder: (context, animated, _) =>
          Text(animated.round().toString(), style: style),
    );
  }
}
