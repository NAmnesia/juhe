import 'package:flutter/material.dart';

/// 颜色令牌 —— 对齐 D:\wenku 档案式单色纸面与构成主义朱红强调体系。
///
/// 保持所有公开常量名不变以兼容现有组件与回归测试。
class AppColors {
  AppColors._();

  // ── 画布与表面（Wenku 暖纸浅底 + 净白纸面）──────────────────────────
  static const background = Color(0xFFF4F3EF);
  static const surface = Color(0xFFFDFCFA);
  static const surfaceSunken = Color(0xFFECEAE3);

  // ── 强调色（档案碳墨主色 + 构成主义朱红警示）────────────────────────
  static const primary = Color(0xFF181818);
  static const primaryStrong = Color(0xFF181818);
  static const primaryContainer = Color(0xFFEBE9E1);

  // ── 文本梯级（WCAG AA 达标）─────────────────────────────────────────
  static const textPrimary = Color(0xFF181818);
  static const textSecondary = Color(0xFF5A6058);
  static const textTertiary = Color(0xFF6B7169);

  static const separator = Color(0xFFD8DBD5);

  // ── 状态语义色（克制档案色阶）───────────────────────────────────────
  static const statusPendingShipment = Color(0xFF50545C);
  static const statusTransit = Color(0xFF585E56);
  static const statusDelivering = Color(0xFF8A4A00);
  static const statusArrived = Color(0xFFC83025); // 构成主义朱红：待取高优先级
  static const statusPickedUp = Color(0xFF216843);
  static const statusArchived = Color(0xFF6B7169);

  static const statusRejected = Color(0xFFC83025);

  // ── 墨色表面（SnackBar）──────────────────────────────────────────────
  static const inkSurface = Color(0xFF181818);
  static const onInkPrimary = Color(0xFFFDFCFA);

  static const urgentBg = Color(0xFFFBEAE8);
}

/// 间距令牌
class AppSpacing {
  AppSpacing._();

  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

/// 圆角令牌 —— 对齐 Wenku 档案式硬朗圆角体系（panelRadius = 4.0）
class AppRadius {
  AppRadius._();

  static const xs = 3.0;
  static const sm = 4.0;
  static const md = 4.0;
  static const lg = 6.0;
  static const pill = 999.0;

  static BorderRadius get xsAll => BorderRadius.circular(xs);
  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get pillAll => BorderRadius.circular(pill);
}
