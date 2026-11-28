/// 来源平台与本地捕获通道徽标（支持淘宝、京东、拼多多、菜鸟、顺丰、丰巢、多多驿站、散件等）
library;

import 'package:flutter/material.dart';

import '../archive/archive_design.dart';
import '../constants/app_constants.dart';

class PlatformBadge extends StatelessWidget {
  final String? platform;

  const PlatformBadge({super.key, this.platform});

  @override
  Widget build(BuildContext context) {
    final (name, color, icon) = _getPlatformMeta(platform);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: AppRadius.xsAll,
        border: Border.all(
          color: color.withValues(alpha: 0.28),
          width: 0.6,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3.5),
          Text(
            name,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  (String, Color, IconData) _getPlatformMeta(String? platform) {
    switch (platform?.toLowerCase()) {
      case 'taobao':
      case 'tmall':
        return ('淘宝', const Color(0xFFD9480F), Icons.shopping_bag_outlined);
      case 'cainiao':
        return ('菜鸟驿站', const Color(0xFF0A66C2), Icons.storefront_outlined);
      case 'jd':
        return ('京东', const Color(0xFFC83025), Icons.flash_on_rounded);
      case 'pdd':
        return ('拼多多', const Color(0xFFC83025), Icons.local_fire_department_rounded);
      case 'pdd_station':
        return ('多多驿站', const Color(0xFFC83025), Icons.inventory_2_outlined);
      case 'sf':
        return ('顺丰', ArchiveDesign.ink, Icons.local_shipping_outlined);
      case 'fcbox':
        return ('丰巢', const Color(0xFFB57200), Icons.grid_view_rounded);
      case 'douyin':
        return ('抖音', const Color(0xFF181818), Icons.music_note_rounded);
      case 'manual':
        return ('单号查件', const Color(0xFF3D453F), Icons.manage_search_rounded);
      case 'local':
        return ('本地取件', const Color(0xFF3D453F), Icons.sms_outlined);
      default:
        return ('快递', const Color(0xFF4B524D), Icons.local_shipping_outlined);
    }
  }
}
