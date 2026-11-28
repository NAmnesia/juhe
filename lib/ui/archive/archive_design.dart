/// 「聚合」档案式视觉与液态玻璃设计语言（源自 D:\wenku UI 设计规范）
///
/// 特征：
/// - 暖纸浅底 `#F4F3EF` + 净面 `#FDFCFA` + 碳墨 `#181818` + 0.5px hairline 线框；
/// - 中性炭灰深色模式 `#191919` / `#242424` / `#2D2D2D`；
/// - 构成主义朱红 `#C83025` 作为唯一高警示/聚焦色，与构成主义图标视觉统一；
/// - 4px 档案硬朗圆角、等宽编号索引 (`01 / PARCEL INDEX`)、四角对位标 (`ArchiveRegistration`)、
///   顶部浅磨砂档案几何底纹 (`ArchiveBackdrop`) 与底部悬浮液态玻璃胶囊导航 (`ArchiveGlassDock`)。
library;

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class ArchiveDesign {
  static const background = Color(0xFFF4F3EF);
  static const surface = Color(0xFFFDFCFA);
  static const sunken = Color(0xFFECEAE3);
  static const milk = Color(0xFFFEFDF8);
  static const ink = Color(0xFF181818);
  static const muted = Color(0xFF5D635B);
  static const hairline = Color(0xFFD8DBD5);

  /// 构成主义朱红：仅用于紧急标识、焦点徽标与图标主色呼应
  static const constructivistRed = Color(0xFFC83025);

  static const darkBackground = Color(0xFF191919);
  static const darkSurface = Color(0xFF242424);
  static const darkSunken = Color(0xFF1F1F1F);
  static const darkRaised = Color(0xFF2D2D2D);
  static const darkRaisedHigh = Color(0xFF3A3A3A);
  static const darkOutline = Color(0xFF3C3C3C);
  static const darkInk = Color(0xFFF2F2F2);
  static const darkMuted = Color(0xFFB7B7B7);
  static const darkMilk = Color(0xFFF6F6F6);

  static const panelRadius = 4.0;
  static const chipRadius = 3.0;
  static const dockHeight = 56.0;
  static const dockClearance = 104.0;

  static BorderRadius get panelRadiusAll => BorderRadius.circular(panelRadius);
  static BorderRadius get chipRadiusAll => BorderRadius.circular(chipRadius);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bgOf(BuildContext context) =>
      isDark(context) ? darkBackground : background;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color sunkenOf(BuildContext context) =>
      isDark(context) ? darkSunken : sunken;

  static Color inkOf(BuildContext context) => isDark(context) ? darkInk : ink;

  static Color mutedOf(BuildContext context) =>
      isDark(context) ? darkMuted : muted;

  static Color hairlineOf(BuildContext context) =>
      isDark(context) ? darkOutline : hairline;

  static TextStyle codeStyle(BuildContext context, {Color? color}) => TextStyle(
        fontFamily: 'monospace',
        fontSize: 9.5,
        height: 1.35,
        letterSpacing: 1.05,
        fontWeight: FontWeight.w600,
        color: color ?? mutedOf(context),
      );
}

/// 档案式顶栏：左上构成主义方章（「聚」）+ 粗体主标题 + 等宽档案编号
class ArchiveMasthead extends StatelessWidget {
  const ArchiveMasthead({
    super.key,
    required this.title,
    required this.code,
    this.brand = false,
    this.trailing,
  });

  final String title;
  final String code;
  final bool brand;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (brand) ...[
          ExcludeSemantics(
            child: SizedBox(
              width: 32,
              height: 36,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.onSurface,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        '聚',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: scheme.surface,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                  // 构成主义朱红角标点缀
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 7,
                      height: 7,
                      color: ArchiveDesign.constructivistRed,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 11),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 22,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 3),
              ArchiveCode(code),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 10),
          trailing!,
        ],
      ],
    );
  }
}

/// 等宽档案索引编号标签
class ArchiveCode extends StatelessWidget {
  const ArchiveCode(
    this.text, {
    super.key,
    this.inverse = false,
    this.accent = false,
    this.color,
  });

  final String text;
  final bool inverse;
  final bool accent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = color ??
        (accent
            ? Colors.white
            : (inverse ? scheme.surface : ArchiveDesign.mutedOf(context)));
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textScaler: TextScaler.noScaling,
      style: ArchiveDesign.codeStyle(context, color: fg),
    );

    if (inverse || accent) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: accent ? ArchiveDesign.constructivistRed : scheme.onSurface,
          borderRadius: BorderRadius.circular(2),
        ),
        child: label,
      );
    }
    return label;
  }
}

/// 档案式分区标头（编号 + 0.6px 分割线 + 3×3 实心方点 + 标题 + 副标题）
class ArchiveSection extends StatelessWidget {
  const ArchiveSection({
    super.key,
    required this.title,
    required this.code,
    this.subtitle = '',
    this.trailing,
  });

  final String title;
  final String code;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            ArchiveCode(code),
            const SizedBox(width: 9),
            Expanded(
              child: Divider(
                height: 1,
                thickness: 0.6,
                color: ArchiveDesign.hairlineOf(context),
              ),
            ),
            const SizedBox(width: 5),
            SizedBox(
              width: 3,
              height: 3,
              child: ColoredBox(color: scheme.onSurface),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: ArchiveDesign.mutedOf(context),
            ),
          ),
        ],
      ],
    );
  }
}

/// 档案四角 L 型对位标记（用于关键 Hero 卡片与身份码卡片）
class ArchiveRegistration extends StatelessWidget {
  const ArchiveRegistration({
    super.key,
    required this.child,
    this.inset = 0,
    this.color,
  });

  final Widget child;
  final double inset;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _RegistrationPainter(
        color: color ??
            Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
        inset: inset,
      ),
      child: child,
    );
  }
}

class _RegistrationPainter extends CustomPainter {
  const _RegistrationPainter({required this.color, required this.inset});
  final Color color;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    final r = (Offset.zero & size).deflate(inset + 0.5);
    final length = math.min(8.0, math.min(r.width, r.height) / 3);
    if (length <= 0) return;
    for (final (corner, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx + dx * length, corner.dy)
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx, corner.dy + dy * length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RegistrationPainter oldDelegate) =>
      color != oldDelegate.color || inset != oldDelegate.inset;
}

/// 档案风格设置分组卡片（4px 圆角 + 0.5px hairline 边框 + 等宽分组码 S-01）
class ArchiveSettingsCard extends StatelessWidget {
  const ArchiveSettingsCard({
    super.key,
    required this.code,
    required this.title,
    required this.child,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 16),
  });

  final String code;
  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = ArchiveDesign.hairlineOf(context);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: ArchiveDesign.surfaceOf(context),
        borderRadius: ArchiveDesign.panelRadiusAll,
        border: Border.all(color: borderColor, width: 0.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: ArchiveDesign.sunkenOf(context),
                    borderRadius: ArchiveDesign.chipRadiusAll,
                    border: Border.all(color: borderColor, width: 0.5),
                  ),
                  child: Text(
                    code,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// 档案式顶部几何底纹（源自 Wenku ArchiveBackdrop：双斜切透明纸面 + 48px 网格 + 十字标）
class ArchiveBackdrop extends StatelessWidget {
  const ArchiveBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final bg = ArchiveDesign.bgOf(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ColoredBox(
          color: bg,
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: double.infinity,
              height: MediaQuery.viewPaddingOf(context).top + 240,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ArchiveBackdropPainter(
                    color: Theme.of(context).colorScheme.onSurface,
                    top: MediaQuery.viewPaddingOf(context).top,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArchiveBackdropPainter extends CustomPainter {
  const _ArchiveBackdropPainter({required this.color, required this.top});
  final Color color;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = math.min(size.height, top + 240);
    final dark = color.computeLuminance() > 0.5;
    final film = Paint()
      ..color = ArchiveDesign.milk.withValues(alpha: dark ? 0.02 : 0.45);

    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.42, top)
        ..lineTo(size.width, top)
        ..lineTo(size.width, bottom * 0.82)
        ..lineTo(size.width * 0.78, bottom * 0.82)
        ..close(),
      film,
    );
    film.color = ArchiveDesign.milk.withValues(alpha: dark ? 0.012 : 0.28);
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.60, top + 18)
        ..lineTo(size.width, top + 18)
        ..lineTo(size.width, bottom)
        ..lineTo(size.width * 0.92, bottom)
        ..close(),
      film,
    );

    final grid = Paint()
      ..color = color.withValues(alpha: dark ? 0.05 : 0.045)
      ..strokeWidth = 0.5;
    for (var x = 20.0; x < size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, bottom), grid);
    }
    for (var y = top + 4; y < bottom; y += 48) {
      canvas.drawLine(Offset(20, y), Offset(size.width - 20, y), grid);
    }

    grid.color = color.withValues(alpha: 0.18);
    final y = top + 58;
    for (final x in [20.0, size.width - 20]) {
      canvas.drawLine(Offset(x - 3.5, y), Offset(x + 3.5, y), grid);
      canvas.drawLine(Offset(x, y - 3.5), Offset(x, y + 3.5), grid);
    }
  }

  @override
  bool shouldRepaint(_ArchiveBackdropPainter oldDelegate) =>
      color != oldDelegate.color || top != oldDelegate.top;
}

/// 底部悬浮液态玻璃胶囊导航（源自 Wenku GlassDock，面向安卓手机端优化）
class ArchiveGlassDockItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badgeCount;

  const ArchiveGlassDockItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badgeCount = 0,
  });
}

class ArchiveGlassDock extends StatelessWidget {
  const ArchiveGlassDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<ArchiveGlassDockItem> items;

  @override
  Widget build(BuildContext context) {
    final dark = ArchiveDesign.isDark(context);
    final scheme = Theme.of(context).colorScheme;
    final fill = dark
        ? ArchiveDesign.darkSurface.withValues(alpha: 0.84)
        : ArchiveDesign.milk.withValues(alpha: 0.88);
    final border = dark
        ? Colors.white.withValues(alpha: 0.14)
        : ArchiveDesign.ink.withValues(alpha: 0.14);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Container(
          height: ArchiveDesign.dockHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -2,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: border, width: 0.8),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _DockTabButton(
                          item: items[i],
                          selected: i == selectedIndex,
                          activeBg: dark
                              ? Colors.white.withValues(alpha: 0.12)
                              : ArchiveDesign.ink.withValues(alpha: 0.085),
                          activeFg: scheme.onSurface,
                          inactiveFg: ArchiveDesign.mutedOf(context),
                          onTap: () {
                            if (i != selectedIndex) {
                              HapticFeedback.selectionClick();
                              onSelected(i);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTabButton extends StatelessWidget {
  const _DockTabButton({
    required this.item,
    required this.selected,
    required this.activeBg,
    required this.activeFg,
    required this.inactiveFg,
    required this.onTap,
  });

  final ArchiveGlassDockItem item;
  final bool selected;
  final Color activeBg;
  final Color activeFg;
  final Color inactiveFg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? activeFg : inactiveFg;
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      selected ? item.activeIcon : item.icon,
                      size: 20,
                      color: fg,
                    ),
                    if (item.badgeCount > 0)
                      Positioned(
                        right: -8,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 0.5,
                          ),
                          decoration: BoxDecoration(
                            color: ArchiveDesign.constructivistRed,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
