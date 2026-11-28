/// 京东快递（实物包裹）过滤器。
///
/// 保留走传统快递物流的在途与近期已完成实物订单，过滤外卖/秒送/虚拟商品。
library;

final RegExp _jdInstantMinutesReg = RegExp(r'预计\s*\d+\s*分钟|分钟送达|分钟达');

const List<String> _virtualGoodsSignals = [
  '话费充值',
  '手机充值',
  '流量充值',
  '流量包',
  '电子卡',
  '礼品卡',
  'E卡',
  '京东E卡',
  '会员月卡',
  '会员年卡',
  'PLUS会员',
  '视频会员',
  '代金券',
  '优惠券',
  '电影票',
  '游戏点卡',
  'Q币',
  '虚拟充值',
];

bool _looksLikeVirtualWare(Map<String, dynamic> item) {
  final wareList = item['wareInfoList'];
  if (wareList is! List || wareList.isEmpty) return false;
  final names = <String>[];
  for (final w in wareList) {
    if (w is Map) {
      final n = (w['wareName'] ?? w['wname'] ?? '').toString().trim();
      if (n.isNotEmpty) names.add(n);
    }
  }
  if (names.isEmpty) return false;
  final joined = names.join(' ');
  return _virtualGoodsSignals.any(joined.contains);
}

/// 判断京东订单是否为快递包裹（含在途件与近期已完成实物包裹）。
///
/// 判定顺序：
/// 1. 结构/文案带即时配送标记 → 不是快递；
/// 2. `progressInfo.progressId=logistics` 或 `progressLink` 含物流路径 → 是快递；
/// 3. 活跃生命周期（未发货/待收货等）→ 保留；
/// 4. 已完成/已签收但携带非虚拟实物商品信息（`wareInfoList` 非空且非虚拟商品）→ 保留为历史实物包裹，
///    便于用户查看历史记录与按需补拉完整路线；
/// 5. 其余无物流结构且无实物商品信息的终态订单 → 排除。
bool isJdCourierDelivery(Map<String, dynamic> item) {
  if (hasJdInstantDeliveryMarker(item)) return false;
  final progRaw = item['progressInfo'];
  final prog = progRaw is Map ? progRaw : null;

  // 骑手/即时配送文案：即使没有 progressInfo 也不是快递。
  final instantText =
      '${item['message'] ?? ''} ${item['messageTitle'] ?? ''} '
      '${prog?['content'] ?? ''} ${prog?['tip'] ?? ''}';
  if (looksLikeJdInstantDeliveryText(instantText)) return false;

  if ((prog?['progressId']?.toString() ?? '') == 'logistics') return true;
  final progLink = (prog?['progressLink']?.toString() ?? '').toLowerCase();
  if (progLink.contains('wuliu') || progLink.contains('logistics')) return true;

  // 活跃生命周期：不能因为没有 progressInfo 就丢单。
  final statusInfoRaw = item['orderStatusInfo'];
  final statusInfo = statusInfoRaw is Map ? statusInfoRaw : null;
  final status =
      '${statusInfo?['orderStatusName'] ?? ''} '
      '${item['orderStatusName'] ?? ''} ${item['orderStatus'] ?? ''}';
  const activeCn = [
    '待发货', '等待发货', '待出库', '待收货', '运输中', '派送中', '已出库', '正在出库',
  ];
  if (activeCn.any(status.contains)) return true;
  final s = status.toLowerCase();
  if (s.contains('waitdeliver') ||
      s.contains('waitreceive') ||
      s.contains('shipping') ||
      s.contains('delivering')) {
    return true;
  }

  // 近期已完成实物订单：京东列表接口常在订单完成后移除 progressInfo，
  // 只要带有非虚拟实物商品列表（wareInfoList），仍保留进「已完成」供查阅与补拉轨迹。
  final wareList = item['wareInfoList'];
  if (wareList is List && wareList.isNotEmpty && !_looksLikeVirtualWare(item)) {
    final isCompleted = status.contains('完成') ||
        status.contains('签收') ||
        s.contains('accomplish') ||
        s.contains('complete') ||
        s.contains('finish');
    if (isCompleted) return true;
  }

  return false;
}

/// 即时配送 / 外卖的结构标记。
bool hasJdInstantDeliveryMarker(Map<String, dynamic> item) {
  final deals = item['specialDealList'];
  if (deals is List) {
    for (final deal in deals) {
      if (deal is Map && _isTruthy(deal['isStore2Home'])) return true;
    }
  }

  final prog = item['progressInfo'];
  final detail = item['orderDetailLink'];
  final text = <String>[
    if (prog is Map) prog['progressLink']?.toString() ?? '',
    if (detail is Map) detail['url']?.toString() ?? '',
  ].join(' ').toLowerCase();
  return text.contains('store2home') ||
      text.contains('instant') ||
      text.contains('daojia');
}

/// 状态/进展文案里的即时配送信号（用于没有 JSON 结构的 DOM 兜底）。
bool looksLikeJdInstantDeliveryText(String text) {
  const signals = ['骑手', '达达', '秒送', '京东到家', '小时达', '即时配送'];
  if (signals.any(text.contains)) return true;
  return _jdInstantMinutesReg.hasMatch(text);
}

bool _isTruthy(Object? value) {
  if (value is bool) return value;
  final s = value?.toString().toLowerCase() ?? '';
  return s == 'true' || s == '1';
}
