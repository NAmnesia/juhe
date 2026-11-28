/// 纯本地短信与系统通知栏取件码正则解析引擎 - 纯 Dart
///
/// 参考 shareven/parcel、SongZX0106/PickCode 与 Xiaomi-HyperOs-pickup-code-grabber
/// 的规则思路，全面覆盖顺丰速运、丰巢快递柜、菜鸟驿站、多多驿站、兔喜/妈妈驿站、
/// 京东便民柜及用户自定义规则。全程本地计算，不联网、不上传正文。
library;

import '../models/identity_code.dart';
import '../models/package.dart';

/// 捕获渠道
enum CaptureSourceChannel {
  sms,
  notification,
  manualPaste,
}

extension CaptureSourceChannelX on CaptureSourceChannel {
  String get label {
    switch (this) {
      case CaptureSourceChannel.sms:
        return '短信';
      case CaptureSourceChannel.notification:
        return '通知栏';
      case CaptureSourceChannel.manualPaste:
        return '文本粘贴';
    }
  }
}

/// 用户自定义取件码正则规则
class CustomPickupRule {
  final String id;
  final String name;
  final String keyword;
  final String codePattern;
  final String stationPattern;
  final String sourceTag;
  final bool enabled;

  const CustomPickupRule({
    required this.id,
    required this.name,
    this.keyword = '',
    required this.codePattern,
    this.stationPattern = '',
    this.sourceTag = '自定义',
    this.enabled = true,
  });

  CustomPickupRule copyWith({
    String? name,
    String? keyword,
    String? codePattern,
    String? stationPattern,
    String? sourceTag,
    bool? enabled,
  }) {
    return CustomPickupRule(
      id: id,
      name: name ?? this.name,
      keyword: keyword ?? this.keyword,
      codePattern: codePattern ?? this.codePattern,
      stationPattern: stationPattern ?? this.stationPattern,
      sourceTag: sourceTag ?? this.sourceTag,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'keyword': keyword,
        'codePattern': codePattern,
        'stationPattern': stationPattern,
        'sourceTag': sourceTag,
        'enabled': enabled,
      };

  factory CustomPickupRule.fromJson(Map<dynamic, dynamic> json) {
    return CustomPickupRule(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      keyword: (json['keyword'] ?? '').toString(),
      codePattern: (json['codePattern'] ?? '').toString(),
      stationPattern: (json['stationPattern'] ?? '').toString(),
      sourceTag: (json['sourceTag'] ?? '自定义').toString(),
      enabled: json['enabled'] != false,
    );
  }
}

/// 解析产出的结构化取件码记录
class ParsedPickupRecord {
  final String id;
  final String pickupCode;
  final CourierType courier;
  final String stationName;
  final String sourceTag; // 如：顺丰 / 丰巢 / 菜鸟驿站 / 多多驿站 / 兔喜 / 妈妈驿站 / 京东 / 散件
  final String platformCode; // 如：sf / fcbox / cainiao / pdd_station / jd / local
  final String trackingNumber;
  final String trackingTail; // 运单号后四位（用于跨模块融合回填）
  final String snippet; // 脱敏/精简摘要
  final CaptureSourceChannel channel;
  final DateTime capturedAt;
  final bool isOverdueWarning;
  final IdentityCodeType? identityCodeType;

  const ParsedPickupRecord({
    required this.id,
    required this.pickupCode,
    required this.courier,
    required this.stationName,
    required this.sourceTag,
    required this.platformCode,
    this.trackingNumber = '',
    this.trackingTail = '',
    this.snippet = '',
    required this.channel,
    required this.capturedAt,
    this.isOverdueWarning = false,
    this.identityCodeType,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'pickupCode': pickupCode,
        'courier': courier.name,
        'stationName': stationName,
        'sourceTag': sourceTag,
        'platformCode': platformCode,
        'trackingNumber': trackingNumber,
        'trackingTail': trackingTail,
        'snippet': snippet,
        'channel': channel.name,
        'capturedAt': capturedAt.toIso8601String(),
        'isOverdueWarning': isOverdueWarning,
        'identityCodeType': identityCodeType?.name,
      };

  factory ParsedPickupRecord.fromJson(Map<dynamic, dynamic> json) {
    final courierName = (json['courier'] ?? 'other').toString();
    final courier = CourierType.values.firstWhere(
      (c) => c.name == courierName,
      orElse: () => CourierType.other,
    );
    final channelName = (json['channel'] ?? 'sms').toString();
    final channel = CaptureSourceChannel.values.firstWhere(
      (c) => c.name == channelName,
      orElse: () => CaptureSourceChannel.sms,
    );
    return ParsedPickupRecord(
      id: (json['id'] ?? '').toString(),
      pickupCode: (json['pickupCode'] ?? '').toString(),
      courier: courier,
      stationName: (json['stationName'] ?? '').toString(),
      sourceTag: (json['sourceTag'] ?? '散件').toString(),
      platformCode: (json['platformCode'] ?? 'local').toString(),
      trackingNumber: (json['trackingNumber'] ?? '').toString(),
      trackingTail: (json['trackingTail'] ?? '').toString(),
      snippet: (json['snippet'] ?? '').toString(),
      channel: channel,
      capturedAt: DateTime.tryParse((json['capturedAt'] ?? '').toString()) ??
          DateTime.now(),
      isOverdueWarning: json['isOverdueWarning'] == true,
      identityCodeType:
          IdentityCodeTypeX.fromKey(json['identityCodeType']?.toString()),
    );
  }
}

/// 纯本地取件码解析引擎
class LocalPickupParser {
  LocalPickupParser._();

  /// 强否定词（银行验证码、登录动态码、外卖取餐码、营销短信等直接排除）
  static const List<String> _rejectKeywords = [
    '登录验证码',
    '动态验证码',
    '支付密码',
    '转账',
    '验证码切勿泄露',
    '打死不要告诉',
    '外卖',
    '美团外卖',
    '饿了么',
    '取餐码',
    '餐品已送达',
    '电影票',
    '验证码为',
    '您的验证码',
    '退订回T',
    '回TD退订',
  ];

  /// 快递/驿站/快递柜正向关键词
  static const List<String> _positiveKeywords = [
    '取件码',
    '取货码',
    '提货码',
    '签收码',
    '校验码',
    '开箱码',
    '取件凭证',
    '菜鸟驿站',
    '多多驿站',
    '拼多多驿站',
    '丰巢',
    '顺丰',
    '兔喜',
    '妈妈驿站',
    '快递柜',
    '驿站',
    '自提柜',
    '自提点',
    '代收点',
    '快递超市',
    '熊猫快收',
    '近邻宝',
    '速递易',
    '蓝店',
    '蜜罐',
    '京东快递',
    '京东便民柜',
    '驿收发',
    '包裹已到',
    '快件已到',
    '已存入',
    '已放至',
    '凭码取件',
  ];

  /// 快速预过滤：判断短信/通知是否可能包含快递取件码（非快递正文不落盘、不解析）
  static bool isCandidateText(String text, {String sender = ''}) {
    final normalized = '$sender $text'.trim();
    if (normalized.length < 6) return false;
    final hasPositive = _positiveKeywords.any(normalized.contains);
    if (!hasPositive) return false;
    // 只有包含明显取件特征且不是纯验证码/取餐短信才放行
    if (_rejectKeywords.any(normalized.contains)) {
      final hasStrongParcel = normalized.contains('取件码') ||
          normalized.contains('丰巢') ||
          normalized.contains('菜鸟驿站') ||
          normalized.contains('多多驿站') ||
          normalized.contains('顺丰') ||
          normalized.contains('快递柜') ||
          normalized.contains('签收码');
      if (!hasStrongParcel) return false;
    }
    return true;
  }

  /// 常见取件码正则（按精确度从高到低排列）
  static final List<RegExp> _builtinCodePatterns = [
    // 1. 菜鸟/驿站三段货架码（如 16-2-3048, A-12-305, 8-1-23）
    RegExp(
      r'(?:取件码|取货码|提货码|货架码|凭|编号|码)[为是:：\s【\[]*([A-Za-z0-9]{1,4}[-—][A-Za-z0-9]{1,4}[-—][A-Za-z0-9]{1,6})',
    ),
    // 2. 显式标注的取件码 / 签收码 / 校验码 / 开箱码 / 提货码
    RegExp(
      r'(?:取件码|取货码|提货码|签收码|校验码|开箱码|取件口令|验证码)[为是:：\s【\[「]*([A-Za-z0-9][A-Za-z0-9\-]{2,14})',
    ),
    // 3. 「凭 12345678 取件」或「凭【12-3-456】到…」
    RegExp(
      r'凭[【\[「\s]*([A-Za-z0-9][A-Za-z0-9\-]{3,14})[】\]」\s]*(?:到|至|前往|取件|取货|提货|开柜|开箱|领取|签收)',
    ),
    // 4. 丰巢常见「取件码为 12345678」或「密码 12345678」
    RegExp(
      r'(?:取件密码|开柜密码|取件码|密码)[为是:：\s【\[]*(\d{6,8})',
    ),
    // 5. 裸三段货架码（如 12-3-4567）
    RegExp(r'(?<![0-9\-])(\d{1,3}-\d{1,3}-\d{2,5})(?![0-9\-])'),
  ];

  static final RegExp _phone11Reg = RegExp(r'^1[3-9]\d{9}$');
  static final RegExp _dateLikeReg = RegExp(r'^(20\d{2}|19\d{2})[-/]?\d{2}');
  static final RegExp _yearMonthDayReg = RegExp(r'^\d{4}-\d{1,2}-\d{1,2}$');
  static final RegExp _trackingFullReg = RegExp(
    r'(?:运单号|单号|快递单号|快件单号|包裹号)[为是:：\s]*([A-Za-z]{0,3}\d{9,18})',
  );
  static final RegExp _sfTrackingReg = RegExp(r'\b(SF\d{11,15})\b', caseSensitive: false);
  static final RegExp _jtTrackingReg = RegExp(r'\b(JT\d{11,15})\b', caseSensitive: false);
  static final RegExp _ytTrackingReg = RegExp(r'\b(YT\d{11,15})\b', caseSensitive: false);
  static final RegExp _jdTrackingReg = RegExp(r'\b(JD[A-Z0-9]{10,16})\b', caseSensitive: false);
  static final RegExp _tail4Reg = RegExp(
    r'(?:尾号|单号后四位|后四位|后4位|末四位)[为是:：\s]*([0-9A-Za-z]{4})',
  );
  static final RegExp _bracketSignReg = RegExp(r'【([^】]{2,20})】');
  static final List<RegExp> _stationPatterns = [
    RegExp(r'(?:已到达|已送达|已存入|已放至|已投放至|已投递至|存放在|放置于|到达|放至|前往|请到|请至)([^，。,.!！；;\n]{2,28}?(?:驿站|快递柜|丰巢柜|智能柜|自提柜|自提点|代收点|快递超市|服务点|营业点|合作点|便民柜|丰巢|兔喜|近邻宝|速递易|熊猫快收))'),
    RegExp(r'(?:地址|地点|位置|驿站|柜机)[为是:：\s]*([^，。,.!！；;\n]{3,32})'),
  ];

  /// 解析单条短信/通知文本，命中则返回 [ParsedPickupRecord]，否则返回 null
  static ParsedPickupRecord? parse(
    String rawText, {
    String sender = '',
    CaptureSourceChannel channel = CaptureSourceChannel.sms,
    DateTime? timestamp,
    List<CustomPickupRule> customRules = const [],
  }) {
    final rawClean = rawText.replaceAll('\r', ' ').replaceAll('\n', ' ').trim();
    if (rawClean.isEmpty) return null;
    // 限制解析长度，防止超长文本触发用户自定义正则回溯卡顿
    final text = rawClean.length > 600 ? rawClean.substring(0, 600) : rawClean;

    final now = timestamp ?? DateTime.now();

    // 1. 先跑用户自定义规则（高优先级，适配地方小驿站）
    for (final rule in customRules) {
      if (!rule.enabled || rule.codePattern.trim().isEmpty) continue;
      if (rule.keyword.trim().isNotEmpty &&
          !text.contains(rule.keyword.trim()) &&
          !sender.contains(rule.keyword.trim())) {
        continue;
      }
      try {
        final codeMatch = RegExp(rule.codePattern).firstMatch(text);
        if (codeMatch != null) {
          final rawCode = (codeMatch.groupCount >= 1
                  ? codeMatch.group(1)
                  : codeMatch.group(0))
              ?.trim();
          if (rawCode != null && _isValidPickupCode(rawCode)) {
            var station = '';
            if (rule.stationPattern.trim().isNotEmpty) {
              final stMatch = RegExp(rule.stationPattern).firstMatch(text);
              if (stMatch != null) {
                station = (stMatch.groupCount >= 1
                        ? stMatch.group(1)
                        : stMatch.group(0))
                    ?.trim() ??
                    '';
              }
            }
            if (station.isEmpty) station = _extractStation(text, sender);
            return _buildRecord(
              text: text,
              sender: sender,
              code: rawCode,
              stationOverride: station,
              sourceTagOverride: rule.sourceTag,
              channel: channel,
              capturedAt: now,
            );
          }
        }
      } catch (_) {
        // 忽略非法用户正则，不崩主流程
      }
    }

    // 2. 内置规则预过滤
    if (!isCandidateText(text, sender: sender)) return null;

    // 3. 提取取件码
    String? extractedCode;
    for (final reg in _builtinCodePatterns) {
      final m = reg.firstMatch(text);
      if (m != null) {
        final candidate = m.group(1)?.trim() ?? '';
        if (_isValidPickupCode(candidate)) {
          extractedCode = candidate;
          break;
        }
      }
    }
    if (extractedCode == null || extractedCode.isEmpty) return null;

    return _buildRecord(
      text: text,
      sender: sender,
      code: extractedCode,
      channel: channel,
      capturedAt: now,
    );
  }

  static ParsedPickupRecord _buildRecord({
    required String text,
    required String sender,
    required String code,
    String? stationOverride,
    String? sourceTagOverride,
    required CaptureSourceChannel channel,
    required DateTime capturedAt,
  }) {
    final fullCombined = '$sender $text';
    final trackingNumber = _extractTrackingNumber(text);
    final trackingTail = _extractTrackingTail(text, trackingNumber);
    var courier = _inferCourier(fullCombined, trackingNumber);
    final station = (stationOverride != null && stationOverride.isNotEmpty)
        ? stationOverride
        : _extractStation(text, sender);
    final (sourceTag, platformCode) = _classifySource(
      fullCombined: fullCombined,
      station: station,
      courier: courier,
      sourceTagOverride: sourceTagOverride,
    );
    if (courier == CourierType.other && platformCode == 'sf') {
      courier = CourierType.sf;
    } else if (courier == CourierType.other && platformCode == 'jd') {
      courier = CourierType.jd;
    }

    final overdue = text.contains('滞留') ||
        text.contains('超时') ||
        text.contains('逾期') ||
        text.contains('即将退回') ||
        text.contains('尽快取') ||
        text.contains('超期');

    final identityType = inferIdentityCodeType(
      stationName: station,
      description: text,
      platform: platformCode,
      rawText: fullCombined,
    );

    final stableKey =
        'LOCAL_${platformCode}_${code}_${trackingTail.isNotEmpty ? trackingTail : station.hashCode.abs()}';

    return ParsedPickupRecord(
      id: stableKey,
      pickupCode: code,
      courier: courier,
      stationName: station.isNotEmpty ? station : sourceTag,
      sourceTag: sourceTag,
      platformCode: platformCode,
      trackingNumber: trackingNumber,
      trackingTail: trackingTail,
      snippet: _buildSnippet(text),
      channel: channel,
      capturedAt: capturedAt,
      isOverdueWarning: overdue,
      identityCodeType: identityType,
    );
  }

  static bool _isValidPickupCode(String code) {
    final c = code.trim();
    if (c.length < 3 || c.length > 15) return false;
    if (_phone11Reg.hasMatch(c)) return false;
    if (_dateLikeReg.hasMatch(c) && !c.contains('-')) return false;
    if (_yearMonthDayReg.hasMatch(c)) return false;
    if (c.contains('*')) return false;
    // 必须包含至少一个数字
    if (!RegExp(r'\d').hasMatch(c)) return false;
    // 排除纯长单号（>=11位纯数字）
    if (RegExp(r'^\d{11,}$').hasMatch(c)) return false;
    return true;
  }

  static String _extractTrackingNumber(String text) {
    for (final reg in [
      _trackingFullReg,
      _sfTrackingReg,
      _jtTrackingReg,
      _ytTrackingReg,
      _jdTrackingReg,
    ]) {
      final m = reg.firstMatch(text);
      if (m != null) {
        final v = m.group(1)?.trim().toUpperCase() ?? '';
        if (v.length >= 9 && !_phone11Reg.hasMatch(v)) return v;
      }
    }
    return '';
  }

  static String _extractTrackingTail(String text, String fullTracking) {
    if (fullTracking.length >= 4) {
      return fullTracking.substring(fullTracking.length - 4);
    }
    final m = _tail4Reg.firstMatch(text);
    if (m != null) return m.group(1)!.trim().toUpperCase();
    return '';
  }

  static CourierType _inferCourier(String text, String trackingNumber) {
    if (trackingNumber.isNotEmpty) {
      final byTn = courierFromTrackingNumber(trackingNumber);
      if (byTn != CourierType.other) return byTn;
    }
    final byName = courierFromName(text);
    if (byName != CourierType.other) return byName;
    if (text.contains('顺丰')) return CourierType.sf;
    return CourierType.other;
  }

  static String _extractStation(String text, String sender) {
    for (final reg in _stationPatterns) {
      final m = reg.firstMatch(text);
      if (m != null) {
        final s = _cleanStation(m.group(1) ?? '');
        if (s.length >= 2) return s;
      }
    }
    // 回退到短信签名【xxx】
    for (final m in _bracketSignReg.allMatches('$sender $text')) {
      final sign = _cleanStation(m.group(1) ?? '');
      if (sign.isNotEmpty &&
          (sign.contains('驿站') ||
              sign.contains('丰巢') ||
              sign.contains('顺丰') ||
              sign.contains('兔喜') ||
              sign.contains('快递') ||
              sign.contains('柜') ||
              sign.contains('代收'))) {
        return sign;
      }
    }
    return '';
  }

  static String _cleanStation(String raw) {
    return raw
        .replaceAll(RegExp(r'^[，。,.!！:：\s【\[]+'), '')
        .replaceAll(RegExp(r'[，。,.!！:：\s】\]]+$'), '')
        .trim();
  }

  static (String, String) _classifySource({
    required String fullCombined,
    required String station,
    required CourierType courier,
    String? sourceTagOverride,
  }) {
    if (sourceTagOverride != null && sourceTagOverride.trim().isNotEmpty) {
      return (sourceTagOverride.trim(), 'local');
    }
    if (fullCombined.contains('丰巢') || station.contains('丰巢')) {
      return ('丰巢', 'fcbox');
    }
    if (fullCombined.contains('多多驿站') ||
        fullCombined.contains('拼多多驿站') ||
        fullCombined.contains('多多买菜')) {
      return ('多多驿站', 'pdd_station');
    }
    if (fullCombined.contains('菜鸟驿站') || fullCombined.contains('菜鸟')) {
      return ('菜鸟驿站', 'cainiao');
    }
    if (fullCombined.contains('顺丰') || courier == CourierType.sf) {
      return ('顺丰', 'sf');
    }
    if (fullCombined.contains('京东') || courier == CourierType.jd) {
      return ('京东', 'jd');
    }
    if (fullCombined.contains('兔喜')) {
      return ('兔喜', 'local');
    }
    if (fullCombined.contains('妈妈驿站')) {
      return ('妈妈驿站', 'local');
    }
    if (fullCombined.contains('近邻宝')) {
      return ('近邻宝', 'local');
    }
    if (fullCombined.contains('速递易')) {
      return ('速递易', 'local');
    }
    if (fullCombined.contains('熊猫快收')) {
      return ('熊猫快收', 'local');
    }
    return ('本地取件', 'local');
  }

  static String _buildSnippet(String text) {
    // 脱敏 11 位手机号，减少本地摘要中的隐私暴露
    final masked = text.replaceAllMapped(
      RegExp(r'(?<!\d)(1[3-9]\d)\d{4}(\d{4})(?!\d)'),
      (m) => '${m[1]}****${m[2]}',
    );
    final compact = masked.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= 72) return compact;
    return '${compact.substring(0, 72)}…';
  }
}
