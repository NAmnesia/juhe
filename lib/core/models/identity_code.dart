/// 驿站身份码类型、分平台打开模式、路由配置与智能归属识别 - 纯 Dart
library;

/// 支持的身份码平台类型
enum IdentityCodeType {
  taobao,
  cainiao,
  pinduoduo,
}

/// 身份码打开策略（支持按平台独立设置）
enum IdentityOpenMode {
  /// 优先在 App 内置 WebView 带本地登录态直开；拦截或不可用时可一键降级官方 App
  webViewFirst,

  /// 直接通过 Android Deep Link 唤起对应官方 App（拼多多默认采用此模式，彻底避免抢号互踢）
  deepLinkDirect,
}

extension IdentityOpenModeX on IdentityOpenMode {
  String get key => name;

  String get label {
    switch (this) {
      case IdentityOpenMode.webViewFirst:
        return '内置页面直开';
      case IdentityOpenMode.deepLinkDirect:
        return '直跳官方 App';
    }
  }

  String get subtitle {
    switch (this) {
      case IdentityOpenMode.webViewFirst:
        return '复用本地登录态直接展示身份码，不可用时可一键降级官方 App';
      case IdentityOpenMode.deepLinkDirect:
        return '直接通过 Deep Link 拉起对应官方 App，不占用/不抢夺官方账号登录态';
    }
  }

  static IdentityOpenMode fromKey(String? value, {IdentityOpenMode? fallback}) {
    for (final mode in IdentityOpenMode.values) {
      if (mode.name == value) return mode;
    }
    return fallback ?? IdentityOpenMode.webViewFirst;
  }
}

/// 单个平台的身份码路由配置（支持用户热更新/自定义）
class IdentityCodeRouteConfig {
  final IdentityCodeType type;
  final String h5Url;
  final String fallbackH5Url;
  final String deepLink;

  const IdentityCodeRouteConfig({
    required this.type,
    required this.h5Url,
    this.fallbackH5Url = '',
    required this.deepLink,
  });

  IdentityCodeRouteConfig copyWith({
    String? h5Url,
    String? fallbackH5Url,
    String? deepLink,
  }) {
    return IdentityCodeRouteConfig(
      type: type,
      h5Url: h5Url ?? this.h5Url,
      fallbackH5Url: fallbackH5Url ?? this.fallbackH5Url,
      deepLink: deepLink ?? this.deepLink,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'h5Url': h5Url,
        'fallbackH5Url': fallbackH5Url,
        'deepLink': deepLink,
      };

  factory IdentityCodeRouteConfig.fromJson(
    IdentityCodeType type,
    Map<dynamic, dynamic>? json,
  ) {
    final defaults = IdentityCodeDefaults.forType(type);
    if (json == null) return defaults;
    final h5 = (json['h5Url'] ?? '').toString().trim();
    final fallbackH5 = (json['fallbackH5Url'] ?? '').toString().trim();
    final dl = (json['deepLink'] ?? '').toString().trim();
    return IdentityCodeRouteConfig(
      type: type,
      h5Url: h5.isNotEmpty ? h5 : defaults.h5Url,
      fallbackH5Url: fallbackH5.isNotEmpty ? fallbackH5 : defaults.fallbackH5Url,
      deepLink: dl.isNotEmpty ? dl : defaults.deepLink,
    );
  }
}

extension IdentityCodeTypeX on IdentityCodeType {
  String get displayName {
    switch (this) {
      case IdentityCodeType.taobao:
        return '淘宝身份码';
      case IdentityCodeType.cainiao:
        return '菜鸟身份码';
      case IdentityCodeType.pinduoduo:
        return '拼多多身份码';
    }
  }

  String get shortName {
    switch (this) {
      case IdentityCodeType.taobao:
        return '淘宝码';
      case IdentityCodeType.cainiao:
        return '菜鸟码';
      case IdentityCodeType.pinduoduo:
        return '多多码';
    }
  }

  String get stationLabel {
    switch (this) {
      case IdentityCodeType.taobao:
        return '淘宝 / 菜鸟驿站';
      case IdentityCodeType.cainiao:
        return '菜鸟驿站';
      case IdentityCodeType.pinduoduo:
        return '多多驿站（直跳官方 App）';
    }
  }

  String get archiveCode {
    switch (this) {
      case IdentityCodeType.taobao:
        return 'ID-01 / TAOBAO';
      case IdentityCodeType.cainiao:
        return 'ID-02 / CAINIAO';
      case IdentityCodeType.pinduoduo:
        return 'ID-03 / PINDUODUO';
    }
  }

  /// 该身份码复用的本地登录态平台 ID
  String get authPlatformId {
    switch (this) {
      case IdentityCodeType.taobao:
      case IdentityCodeType.cainiao:
        return 'taobao';
      case IdentityCodeType.pinduoduo:
        return 'pdd';
    }
  }

  static IdentityCodeType? fromKey(String? value) {
    if (value == null || value.isEmpty) return null;
    for (final t in IdentityCodeType.values) {
      if (t.name == value) return t;
    }
    return null;
  }
}

/// 经验证的默认路由与分平台默认策略
abstract final class IdentityCodeDefaults {
  static const taobaoH5 =
      'https://pages-fast.m.taobao.com/wow/z/uniapp/1011717/last-mile-fe/end-collect-platform/identity-code?x-ssr=true';
  static const taobaoDeepLink =
      'taobao://m.taobao.com/tbopen/index.html?h5Url=https%3A%2F%2Fpages-fast.m.taobao.com%2Fwow%2Fz%2Funiapp%2F1011717%2Flast-mile-fe%2Fend-collect-platform%2Fidentity-code%3Fx-ssr%3Dtrue';

  static const cainiaoH5 =
      'https://market.m.taobao.com/app/cn-yz/multi-activity/authCode.html?bizEntry=ALIPAY_GUOGUO';
  static const cainiaoDeepLink = 'cainiao://router/station_code';

  static const pddH5 = 'https://m.pinduoduo.net/mdkd/package?tab=ID_CODE';
  static const pddFallbackH5 =
      'https://mobile.yangkeduo.com/mdkd/package?tab=ID_CODE';
  static const pddDeepLink =
      'pinduoduo://com.xunmeng.pinduoduo/mdkd/package?tab=ID_CODE&entry_source=11';
  static const pddHomeDeepLink = 'pinduoduo://com.xunmeng.pinduoduo/';

  /// 允许通过 Deep Link 唤起的安全 Scheme 白名单
  static const Set<String> allowedDeepLinkSchemes = {
    'taobao',
    'tbopen',
    'tmall',
    'cainiao',
    'pinduoduo',
    'pdd',
    'https',
  };

  /// 分平台默认打开策略：
  /// - 淘宝 / 菜鸟：优先内置 WebView（复用本地加密登录态，免切 App）
  /// - 拼多多：默认直跳官方 App（避免与手机端官方拼多多抢账号互踢）
  static IdentityOpenMode defaultOpenModeFor(IdentityCodeType type) {
    switch (type) {
      case IdentityCodeType.taobao:
      case IdentityCodeType.cainiao:
        return IdentityOpenMode.webViewFirst;
      case IdentityCodeType.pinduoduo:
        return IdentityOpenMode.deepLinkDirect;
    }
  }

  static IdentityCodeRouteConfig forType(IdentityCodeType type) {
    switch (type) {
      case IdentityCodeType.taobao:
        return const IdentityCodeRouteConfig(
          type: IdentityCodeType.taobao,
          h5Url: taobaoH5,
          fallbackH5Url: cainiaoH5,
          deepLink: taobaoDeepLink,
        );
      case IdentityCodeType.cainiao:
        return const IdentityCodeRouteConfig(
          type: IdentityCodeType.cainiao,
          h5Url: cainiaoH5,
          fallbackH5Url: taobaoH5,
          deepLink: cainiaoDeepLink,
        );
      case IdentityCodeType.pinduoduo:
        return const IdentityCodeRouteConfig(
          type: IdentityCodeType.pinduoduo,
          h5Url: pddH5,
          fallbackH5Url: pddFallbackH5,
          deepLink: pddDeepLink,
        );
    }
  }

  /// 完整阿里 SSO / 菜鸟 / 拼多多 Cookie 域名集合
  static List<String> cookieDomainsFor(IdentityCodeType type) {
    switch (type) {
      case IdentityCodeType.taobao:
      case IdentityCodeType.cainiao:
        return const [
          '.taobao.com',
          '.m.taobao.com',
          'h5.m.taobao.com',
          'h5api.m.taobao.com',
          'login.m.taobao.com',
          'pages-fast.m.taobao.com',
          'market.m.taobao.com',
          'main.m.taobao.com',
          '.cainiao.com',
          'page.cainiao.com',
          'm.cainiao.com',
        ];
      case IdentityCodeType.pinduoduo:
        return const [
          '.yangkeduo.com',
          'mobile.yangkeduo.com',
          '.pinduoduo.com',
          'mobile.pinduoduo.com',
          '.pinduoduo.net',
          'm.pinduoduo.net',
        ];
    }
  }

  /// 校验 H5 链接是否安全（仅允许 https://）
  static bool isValidH5Url(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  /// 校验 Deep Link 是否处于允许的安全 Scheme 白名单内
  static bool isAllowedDeepLink(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme.isEmpty) return false;
    return allowedDeepLinkSchemes.contains(uri.scheme.toLowerCase());
  }
}

/// 根据驿站名、轨迹文案、短信内容或来源平台智能识别所属身份码类型。
IdentityCodeType? inferIdentityCodeType({
  String? stationName,
  String? description,
  String? platform,
  String? rawText,
}) {
  final combined = [
    stationName ?? '',
    description ?? '',
    rawText ?? '',
  ].join(' ').toLowerCase();

  if (combined.contains('多多驿站') ||
      combined.contains('拼多多驿站') ||
      combined.contains('多多代收') ||
      combined.contains('多多买菜') ||
      combined.contains('mdkd')) {
    return IdentityCodeType.pinduoduo;
  }

  if (combined.contains('菜鸟驿站') ||
      combined.contains('菜鸟') ||
      combined.contains('裹裹') ||
      combined.contains('cainiao')) {
    return IdentityCodeType.cainiao;
  }

  if (combined.contains('淘宝驿站') || combined.contains('天猫')) {
    return IdentityCodeType.taobao;
  }

  switch (platform?.toLowerCase()) {
    case 'pdd':
    case 'pdd_station':
      return IdentityCodeType.pinduoduo;
    case 'cainiao':
      return IdentityCodeType.cainiao;
    case 'taobao':
    case 'tmall':
      return IdentityCodeType.taobao;
    default:
      return null;
  }
}
