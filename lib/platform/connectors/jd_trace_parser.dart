/// 京东物流轨迹与链接解析辅助工具 - 纯 Dart
library;

import 'dart:convert';

import '../../core/parser/trace_time.dart';
import '../../core/utils/image_url.dart';

/// 京东 H5 前端脚本可读的非核心 Cookie（`pt_key` 等核心会话继续保留 HttpOnly）
const Set<String> kJdJsReadableCookies = {
  'pt_pin',
  'pwdt_id',
  'shshshfp',
  'shshshfpa',
  'shshshfpb',
  '3ab9d23f7a4b3c9b',
  'mba_muid',
  'mba_sid',
  'fingerprint',
  '_tp',
  '_pst',
  'unpl',
  '__jda',
  '__jdb',
  '__jdc',
  '__jdv',
};

/// 京东单笔物流详情解析结果（纯 Dart，便于单测）
class JdParsedLogistics {
  final String trackingNumber;
  final String carrier;
  final String address;
  final List<Map<String, String>> timelineNodes;

  const JdParsedLogistics({
    required this.trackingNumber,
    required this.carrier,
    required this.address,
    required this.timelineNodes,
  });
}

/// 根据订单信息构建完整京东物流详情页 URL
String buildJdLogisticsUrl({
  required String orderId,
  String? progressLink,
  String? skuId,
  String? shopId,
  String? dealState,
  String? orderType,
}) {
  final link = progressLink?.trim() ?? '';
  if (link.isNotEmpty) {
    return normalizeImageUrl(link);
  }

  if (dealState != null && dealState.isNotEmpty) {
    return Uri.https(
      'trade.m.jd.com',
      '/order/deal_wuliu_jdm.shtml',
      {
        'from': 'orderdetail',
        'dealState': dealState,
        'dealId': orderId,
        'orderType': orderType ?? '',
        'skuid': skuId ?? '',
        'shopid': shopId ?? '',
        'source': 'm_inner_orderList.track_orderTrack',
      },
    ).toString();
  }

  return Uri.https(
    'trade.m.jd.com',
    '/order/deal_wuliu_jdm.shtml',
    {'dealId': orderId},
  ).toString();
}

final _jsonpPrefixReg = RegExp(r'^[A-Za-z_$][\w$.]*\s*\(');

/// 剥离 JSONP 外壳
String _stripJsonp(String raw) {
  var s = raw.trim();
  if (s.startsWith('"') && s.endsWith('"')) {
    try {
      final decoded = jsonDecode(s);
      if (decoded is String) s = decoded.trim();
    } catch (_) {}
  }
  final m = _jsonpPrefixReg.firstMatch(s);
  if (m != null && s.endsWith(')')) {
    s = s.substring(m.end, s.length - 1).trim();
  }
  if (s.endsWith(';')) s = s.substring(0, s.length - 1).trim();
  return s;
}

/// 递归解析京东任意版本物流接口 JSON/JSONP 响应（兼容 `body.tracePointVOList`、
/// `data.traceList`、`wlTraceList`、`orderTrackInfoList`、`orderMessage` 等）。
JdParsedLogistics? parseJdLogisticsPayload(
  String rawPayload, {
  DateTime? now,
}) {
  try {
    final cleaned = _stripJsonp(rawPayload);
    if (cleaned.isEmpty || (!cleaned.startsWith('{') && !cleaned.startsWith('['))) {
      return null;
    }
    final root = jsonDecode(cleaned);
    var trackingNumber = '';
    var carrier = '';
    var address = '';
    final nodes = <Map<String, String>>[];
    final seen = <String>{};

    const trackingKeys = [
      'carriageId',
      'waybillCode',
      'deliveryId',
      'waybillNo',
      'mailNo',
      'trackingNumber',
      'expressNo',
      'logisticsNo',
    ];
    const carrierKeys = [
      'carrier',
      'carrierName',
      'expressCompanyName',
      'companyName',
      'logisticsCompany',
    ];
    const addressKeys = [
      'recvAddr',
      'receiverAddress',
      'receiveAddress',
      'destAddress',
    ];
    const timeKeys = [
      'createTime',
      'msgTime',
      'operateTime',
      'opeTime',
      'stateTime',
      'time',
      'ftime',
      'date',
      'updateTime',
    ];
    const descKeys = [
      'wlStateDesc',
      'opeRemark',
      'content',
      'desc',
      'statusDesc',
      'message',
      'msg',
      'context',
      'text',
      'traceDesc',
    ];
    const titleKeys = ['opeTitle', 'title', 'stateName', 'statusName', 'tag'];

    void tryCollectNode(Map<String, dynamic> m) {
      String? time;
      for (final k in timeKeys) {
        final v = m[k];
        if (v == null) continue;
        final normalized = normalizeTraceTime(v, now: now);
        if (normalized != null) {
          time = normalized;
          break;
        }
      }
      if (time == null) return;

      var desc = '';
      for (final k in descKeys) {
        final v = m[k]?.toString().trim() ?? '';
        if (v.length >= 4) {
          desc = v;
          break;
        }
      }
      var tag = '';
      for (final k in titleKeys) {
        final v = m[k]?.toString().trim() ?? '';
        if (v.isNotEmpty) {
          tag = v;
          break;
        }
      }
      if (desc.isEmpty && tag.length >= 4) {
        desc = tag;
        tag = '';
      }
      if (desc.isEmpty) return;

      final dedupKey = '$time|$desc';
      if (seen.add(dedupKey)) {
        nodes.add({'tag': tag, 'time': time, 'text': desc});
      }
    }

    void walk(dynamic node, int depth) {
      if (depth > 9 || node == null) return;
      if (node is Map) {
        final m = node.cast<String, dynamic>();
        for (final k in trackingKeys) {
          final v = m[k]?.toString().trim() ?? '';
          if (v.length >= 6 && trackingNumber.isEmpty) {
            trackingNumber = v;
          }
        }
        for (final k in carrierKeys) {
          final v = m[k]?.toString().trim() ?? '';
          if (v.isNotEmpty && carrier.isEmpty) {
            carrier = v;
          }
        }
        for (final k in addressKeys) {
          final v = m[k]?.toString().trim() ?? '';
          if (v.length >= 4 && address.isEmpty) {
            address = v;
          }
        }
        tryCollectNode(m);
        for (final v in m.values) {
          if (v is Map || v is List) walk(v, depth + 1);
        }
      } else if (node is List) {
        for (final item in node) {
          walk(item, depth + 1);
        }
      }
    }

    walk(root, 0);
    if (nodes.isEmpty) return null;

    nodes.sort((a, b) => (b['time'] ?? '').compareTo(a['time'] ?? ''));
    return JdParsedLogistics(
      trackingNumber: trackingNumber,
      carrier: carrier,
      address: address,
      timelineNodes: nodes,
    );
  } catch (_) {
    return null;
  }
}

/// 完整日期与京东新版 H5 短日期（YYYY-MM-DD HH:mm[:ss] / MM-DD HH:mm[:ss] / MM/DD HH:mm / MM月DD日 HH:mm）
final _timeRegex = RegExp(
  r'^((?:\d{4}[-/.])?\d{1,2}[-/.]\d{1,2}\s+\d{1,2}:\d{2}(?::\d{2})?|\d{1,2}月\d{1,2}日\s*\d{1,2}:\d{2}(?::\d{2})?)',
);
final _cnMonthDayReg = RegExp(r'^(\d{1,2})月(\d{1,2})日\s*(\d{1,2}:\d{2}(?::\d{2})?)$');
final _skipRegex = RegExp(r'(订单编号|运单号|国内承运人|联系电话|^\d+件$|¥|评论|已售)');
const _noiseWords = {
  '订单跟踪', '联系客服', '复制', '展开详细信息', '展开', '收起', '仓库', '签', '派',
  '等待收货', '已发货', '暂无数据', '查看完整物流', '查看物流',
};
const _logisticsKeywords = [
  '快件', '包裹', '派件', '揽收', '签收', '发往', '到达', '转运', '分拣',
  '投递', '取件', '出库', '配送', '妥投', '物流', '运输', '已下单', '打包',
  '营业部', '驿站', '自提', '丰巢', '京东',
];

String? _normalizeJdDomTimestamp(String raw, {DateTime? now}) {
  final t = raw.trim();
  final cn = _cnMonthDayReg.firstMatch(t);
  if (cn != null) {
    final mm = cn.group(1)!.padLeft(2, '0');
    final dd = cn.group(2)!.padLeft(2, '0');
    return normalizeTraceTime('$mm-$dd ${cn.group(3)!}', now: now);
  }
  return normalizeTraceTime(t.replaceAll('/', '-'), now: now);
}

/// 从 DOM 纯文本中按行状态机解析时间轴节点（{tag, time, text}）。
///
/// 兼容：
/// - 时间在上一行、描述在下一行（旧版 `deal_wuliu_jdm.shtml`）；
/// - 时间与描述在同一行（`11-25 14:30 您的快件已签收`）；
/// - 描述在前、时间在紧随下一行（新版折叠展开卡片）。
List<Map<String, String>> parseJdDomTimeline(String rawText, {DateTime? now}) {
  var text = rawText.trim();
  if (text.startsWith('"') && text.endsWith('"')) {
    text = text.substring(1, text.length - 1).replaceAll(r'\n', '\n');
  }

  final nodes = <Map<String, String>>[];
  final seen = <String>{};
  String? currentTimestamp;
  StringBuffer? pendingDesc;
  String? leadingDescBeforeTime;

  void addNode(String time, String desc) {
    final clean = desc.trim();
    if (clean.length < 4) return;
    final key = '$time|$clean';
    if (seen.add(key)) {
      nodes.add({'tag': '', 'time': time, 'text': clean});
    }
  }

  void flush() {
    final t = currentTimestamp;
    final p = pendingDesc;
    if (t != null && p != null) {
      addNode(t, p.toString());
    }
    pendingDesc = null;
  }

  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    final match = _timeRegex.firstMatch(line);
    if (match != null) {
      final rawTime = match.group(1)!;
      final rest = line.substring(match.end).trim();
      final normTime = _normalizeJdDomTimestamp(rawTime, now: now);
      if (rest.isEmpty && line.length <= 28) {
        flush();
        if (normTime == null) {
          // 越界/非法日期行：清空当前时间，防止其后描述误挂到上一条有效节点
          currentTimestamp = null;
          leadingDescBeforeTime = null;
        } else if (currentTimestamp == null && leadingDescBeforeTime != null) {
          // 新版布局：描述在前、时间在紧邻下一行
          addNode(normTime, leadingDescBeforeTime);
          leadingDescBeforeTime = null;
        } else {
          currentTimestamp = normTime;
          leadingDescBeforeTime = null;
        }
        continue;
      } else if (normTime != null &&
          rest.length >= 4 &&
          !_noiseWords.contains(rest) &&
          !_skipRegex.hasMatch(rest)) {
        // 同行布局：`11-25 14:30 快件已签收`
        flush();
        currentTimestamp = null;
        leadingDescBeforeTime = null;
        addNode(normTime, rest);
        continue;
      }
    }

    if (_noiseWords.contains(line) || _skipRegex.hasMatch(line)) continue;

    final looksLikeDesc =
        line.contains('【') || _logisticsKeywords.any(line.contains);
    if (currentTimestamp != null) {
      if (looksLikeDesc || (pendingDesc != null && line.length >= 4)) {
        if (pendingDesc == null) {
          pendingDesc = StringBuffer(line);
        } else {
          pendingDesc!.write(' $line');
        }
      }
    } else if (looksLikeDesc && line.length >= 4) {
      leadingDescBeforeTime = line;
    }
  }

  flush();
  return nodes;
}

/// 从 cookie 串取出指定 name 的值（首个非空命中）。
String? jdCookieValue(String cookies, String name) {
  for (final part in cookies.split(';')) {
    final idx = part.indexOf('=');
    if (idx <= 0) continue;
    if (part.substring(0, idx).trim() != name) continue;
    final v = part.substring(idx + 1).trim();
    if (v.isNotEmpty) return v;
  }
  return null;
}

/// 校验京东回写 Cookie 是否健康（防止匿名会话降级冲刷已有 pt_key 凭据）。
bool isJdCookieHealthy(String originalCookies, String newCookies) {
  if (newCookies.trim().isEmpty) return false;
  final origKey = jdCookieValue(originalCookies, 'pt_key');
  final newKey = jdCookieValue(newCookies, 'pt_key');
  if (origKey != null) {
    if (newKey == null) return false;
    if (newKey != origKey) return false;
  }
  if (originalCookies.isNotEmpty &&
      newCookies.length < (originalCookies.length * 0.5)) {
    return false;
  }
  return true;
}

/// P30-b ④：同步结束后采集 Cookie 的域列表（**不含** plogin）。
const List<String> kJdPersistCookieHosts = [
  'https://www.jd.com',
  'https://trade.m.jd.com',
  'https://wqs.jd.com',
  'https://api.m.jd.com',
  'https://home.m.jd.com',
];

/// P30-b ① / P30-b′：本轮 Fallback 见登录页 / 已 `setExpired(true)` /
/// 同步开始前就已失效 → 禁止 persist（及成功路径清失效）。
bool shouldSkipJdCookiePersist({
  required bool landedLoginPage,
  required bool markedExpiredThisRound,
  bool alreadyExpiredAtStart = false,
}) =>
    landedLoginPage || markedExpiredThisRound || alreadyExpiredAtStart;
