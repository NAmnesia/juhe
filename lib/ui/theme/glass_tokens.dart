/// 液态玻璃与档案表面令牌（融合 Wenku 暖纸玻璃体系）
library;

import 'package:flutter/material.dart';

class GlassTokens {
  GlassTokens._();

  static const canvasGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFF4F3EF),
      Color(0xFFF4F3EF),
    ],
  );

  // ── Chrome 填充（保持 fillSoft 常量名以兼容既有测试）──────────────────
  static const fill = Color(0xDCFEFDF8);
  static const fillSoft = Color(0xD6FEFDF8);

  // ── 轻玻璃表面 ──────────────────────────────────────────────────────
  static const lightGlassFill = Color(0xE8FDFCFA);
  static const lightGlassBlur = 14.0;
  static const lightGlassBorder = Color(0xFFD8DBD5);

  // ── 档案内容层（4px 圆角 + 0.5px hairline）──────────────────────────
  static const contentFill = Color(0xFFFDFCFA);
  static const contentBorder = Color(0xFFD8DBD5);
  static const arrivedBorder = Color(0xFF181818);

  // ── Chrome 描边 ─────────────────────────────────────────────────────
  static const borderOuter = Color(0x33181818);
  static const borderInner = Color(0xCCFFFFFF);
  static const dispersionCool = Color(0x00000000);
  static const dispersionWarm = Color(0x00000000);

  static const specularHighlight = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x40FFFFFF),
      Color(0x00FFFFFF),
    ],
  );

  static const blurSigma = 18.0;
  static const blurSigmaSoft = 14.0;

  // ── 圆角（Wenku 档案硬朗 4px 卡片 + 胶囊 Chrome）─────────────────────
  static const radius = 4.0;
  static BorderRadius get radiusAll => BorderRadius.circular(radius);

  static const radiusContent = 4.0;
  static BorderRadius get radiusContentAll =>
      BorderRadius.circular(radiusContent);

  static const radiusCapsule = 999.0;
  static BorderRadius get radiusCapsuleAll =>
      BorderRadius.circular(radiusCapsule);

  static final softShadow = <BoxShadow>[
    BoxShadow(
      color: const Color(0xFF181818).withValues(alpha: 0.06),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static final contentShadow = <BoxShadow>[];

  static final lightGlassShadow = <BoxShadow>[
    BoxShadow(
      color: const Color(0xFF181818).withValues(alpha: 0.04),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ];
}
