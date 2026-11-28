/// 档案式与液态玻璃表面组件（适配 Wenku 浅/深双色体系）
library;

import 'dart:ui';

import 'package:flutter/material.dart';

import '../archive/archive_design.dart';
import '../theme/glass_tokens.dart';

/// 功能层液态玻璃（状态条、顶栏圆钮、悬浮药片）
class GlassChrome extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final Color? fill;
  final double? blurSigma;
  final List<BoxShadow>? boxShadow;
  final bool showSpecular;
  final Clip clipBehavior;

  const GlassChrome({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius =
        const BorderRadius.all(Radius.circular(GlassTokens.radius)),
    this.fill,
    this.blurSigma,
    this.boxShadow,
    this.showSpecular = true,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final dark = ArchiveDesign.isDark(context);
    final resolvedFill = fill ??
        (dark
            ? ArchiveDesign.darkSurface.withValues(alpha: 0.82)
            : GlassTokens.fill);
    final sigma = blurSigma ?? GlassTokens.blurSigma;
    final shadows = boxShadow ?? GlassTokens.softShadow;
    final borderColor = dark
        ? ArchiveDesign.darkOutline
        : ArchiveDesign.ink.withValues(alpha: 0.14);

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          clipBehavior: clipBehavior,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: resolvedFill),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: borderRadius,
                        border: Border.all(
                          color: borderColor,
                          width: 0.7,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: padding ?? EdgeInsets.zero,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 轻玻璃块（空态 / 快捷横幅 / 已完成胶囊）
class LightGlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final Color? fill;
  final Color? borderColor;
  final double? blurSigma;
  final List<BoxShadow>? boxShadow;

  const LightGlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius =
        const BorderRadius.all(Radius.circular(GlassTokens.radius)),
    this.fill,
    this.borderColor,
    this.blurSigma,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final dark = ArchiveDesign.isDark(context);
    final resolvedFill = fill ??
        (dark
            ? ArchiveDesign.darkSurface.withValues(alpha: 0.90)
            : GlassTokens.lightGlassFill);
    final resolvedBorder = borderColor ?? ArchiveDesign.hairlineOf(context);
    final sigma = blurSigma ?? GlassTokens.lightGlassBlur;
    final shadows = boxShadow ?? GlassTokens.lightGlassShadow;

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: resolvedFill),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: borderRadius,
                        border: Border.all(
                          color: resolvedBorder,
                          width: 0.65,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: padding ?? EdgeInsets.zero,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 内容层档案卡片表面（4px 硬朗圆角 + 0.6px hairline 线框，支持暗黑自适应）
class ContentSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final Color? fill;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? boxShadow;

  const ContentSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius =
        const BorderRadius.all(Radius.circular(GlassTokens.radiusContent)),
    this.fill,
    this.borderColor,
    this.borderWidth = 0.65,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: fill ?? ArchiveDesign.surfaceOf(context),
          borderRadius: borderRadius,
          border: Border.all(
            color: borderColor ?? ArchiveDesign.hairlineOf(context),
            width: borderWidth,
          ),
          boxShadow: boxShadow ?? GlassTokens.contentShadow,
        ),
        child: child,
      ),
    );
  }
}
