/// 身份码智能打开引擎（彻底修复淘宝 / 菜鸟身份码重复登录问题，拼多多默认直跳官方 App）
///
/// 淘宝 / 菜鸟免登修复要点：
/// 1. 打开前先执行一次轻量 MTOP 令牌轮换（getTimeStamp），确保 `_m_h5_tk` 最新；
/// 2. 注入 Cookie 时对 `_m_h5_tk` / `_tb_token_` / `cna` 等前端必读字段保留 JS 可读
///    （`httpOnly: false`），避免前端 MTOP SDK 读不到签名令牌误判未登录；
/// 3. 补齐 `.m.taobao.com` / `login.m.taobao.com` 等阿里 SSO 域；
/// 4. 不再每次无条件拿旧 Cookie 覆写 WebView 已有有效会话，且用户在身份码页
///    完成登录后自动将最新 Cookie 回写至本地加密存储，后续永久免登复用。
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../core/models/identity_code.dart';
import '../../../platform/storage/platform_auth_store.dart';
import '../../../platform/webview/platform_cookie.dart';
import '../../archive/archive_design.dart';
import '../../providers/identity_code_provider.dart';
import '../../providers/platform_auth_status_provider.dart';

class IdentityCodeLauncher {
  IdentityCodeLauncher._();

  /// 按该平台独立配置或指定模式打开对应身份码
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    IdentityCodeType type, {
    bool forceDeepLink = false,
    bool forceWebView = false,
  }) async {
    final configState = ref.read(identityCodeConfigProvider);
    final route = configState.routeFor(type);
    final mode = configState.openModeFor(type);
    final useDeepLink = forceDeepLink ||
        (!forceWebView && mode == IdentityOpenMode.deepLinkDirect);

    if (useDeepLink) {
      final ok = await launchDeepLink(route.deepLink);
      if (!ok && context.mounted) {
        if (type == IdentityCodeType.pinduoduo) {
          // 拼多多优先尝试拉起官方 App 主界面，避免在未安装时无意走 H5 抢号
          final homeOk = await launchDeepLink(IdentityCodeDefaults.pddHomeDeepLink);
          if (!homeOk && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('未检测到手机已安装官方拼多多 App，请先安装或在身份码页手动切换打开方式'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('未检测到可唤起的官方 App，已自动切换为内置页面出示${type.displayName}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => IdentityCodeWebViewScreen(type: type),
          ),
        );
      }
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IdentityCodeWebViewScreen(type: type),
      ),
    );
  }

  /// 直接通过 Android Deep Link 唤起官方 App（带安全 Scheme 白名单校验）
  static Future<bool> launchDeepLink(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (!IdentityCodeDefaults.isAllowedDeepLink(trimmed)) return false;
    try {
      final uri = Uri.parse(trimmed);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// 直接唤起手机上的官方拼多多 App
  static Future<bool> openOfficialPddApp(BuildContext context) async {
    final ok = await launchDeepLink(IdentityCodeDefaults.pddDeepLink) ||
        await launchDeepLink(IdentityCodeDefaults.pddHomeDeepLink);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('未检测到手机已安装拼多多官方 App'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return ok;
  }
}

/// App 内带本地登录态的身份码 WebView 展示页
class IdentityCodeWebViewScreen extends ConsumerStatefulWidget {
  final IdentityCodeType type;

  const IdentityCodeWebViewScreen({super.key, required this.type});

  @override
  ConsumerState<IdentityCodeWebViewScreen> createState() =>
      _IdentityCodeWebViewScreenState();
}

class _IdentityCodeWebViewScreenState
    extends ConsumerState<IdentityCodeWebViewScreen> {
  static const _mobileUa =
      'Mozilla/5.0 (Linux; Android 14; 25102RKBEC Build/UP1A.231005.007) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';
  static const _mtopAppKey = '12574478';
  static final RegExp _mtopTkReg = RegExp(r'_m_h5_tk=([^;]+)');
  static final RegExp _mtopTkEncReg = RegExp(r'_m_h5_tk_enc=([^;]+)');

  /// 记录本进程内最近一次已同步进 WebView CookieJar 的会话快照，
  /// 避免每次重新打开身份码页面时拿旧 Cookie 把刚登录好的新会话覆盖掉。
  static final Map<String, String> _lastInjectedByPlatform = {};

  late final WebViewController _controller;
  int _progress = 0;
  bool _usingFallbackH5 = false;
  bool _interceptedScheme = false;
  bool _syncingSession = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_mobileUa);

    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setMixedContentMode(MixedContentMode.compatibilityMode));
    }

    _controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onWebResourceError: (err) {
          if (err.isForMainFrame == true && mounted) {
            setState(() => _loadError = err.description);
          }
        },
        onPageFinished: (url) {
          unawaited(_persistSessionIfLoggedIn(url));
        },
        onNavigationRequest: (req) {
          final lower = req.url.toLowerCase();
          if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
            if (mounted) {
              setState(() => _interceptedScheme = true);
            }
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ),
    );

    unawaited(_prepareAndLoad());
  }

  /// 打开淘宝/菜鸟身份码前，先执行一次轻量 MTOP 令牌刷新，确保 `_m_h5_tk` 处于新鲜状态
  Future<String?> _refreshTaobaoMtopTokenIfNeeded(
    PlatformAuthStore authStore,
    String cookies,
  ) async {
    if (widget.type.authPlatformId != 'taobao') return cookies;
    final client = http.Client();
    try {
      final tokenMatch = _mtopTkReg.firstMatch(cookies);
      final token = tokenMatch?.group(1)?.split('_').first ?? '';
      final t = DateTime.now().millisecondsSinceEpoch.toString();
      final dataRaw = jsonEncode({
        'stationType': 'XY',
        'source': '',
        'traceId': '$t-idcode',
      });
      final sign =
          md5.convert(utf8.encode('$token&$t&$_mtopAppKey&$dataRaw')).toString();
      final url =
          'https://h5api.m.taobao.com/h5/mtop.cainiao.pickup.search.getTimeStamp/1.0/?jsv=2.3.18&appKey=$_mtopAppKey&t=$t&sign=$sign&type=jsonp&dataType=jsonp&data=${Uri.encodeComponent(dataRaw)}';
      final resp = await client
          .get(
            Uri.parse(url),
            headers: {
              'User-Agent': _mobileUa,
              'Origin': 'https://h5.m.taobao.com',
              'Referer': 'https://h5.m.taobao.com/',
              'Cookie': cookies,
            },
          )
          .timeout(const Duration(seconds: 4));

      final setCookie = resp.headers['set-cookie'] ?? '';
      final newTk = _mtopTkReg.firstMatch(setCookie)?.group(1);
      final newTkEnc = _mtopTkEncReg.firstMatch(setCookie)?.group(1);
      if (newTk != null || newTkEnc != null) {
        await authStore.updateCookieTokenFields(
          'taobao',
          token: newTk,
          tokenEnc: newTkEnc,
        );
        return authStore.getCookies('taobao') ?? cookies;
      }
    } catch (_) {
      // 网络波动时不阻塞页面加载
    } finally {
      client.close();
    }
    return cookies;
  }

  Future<void> _prepareAndLoad({bool useFallback = false}) async {
    final config = ref.read(identityCodeConfigProvider).routeFor(widget.type);
    final authStore = PlatformAuthStore();
    final platformId = widget.type.authPlatformId;
    var cookies = authStore.getCookies(platformId);

    if (cookies != null && cookies.trim().isNotEmpty) {
      if (platformId == 'taobao') {
        cookies = await _refreshTaobaoMtopTokenIfNeeded(authStore, cookies);
      }
      // 仅当本进程未注入过，或本地存储里的会话串发生变化时才注入，
      // 避免把 WebView 中刚刚手动登录成功的新会话覆盖成旧 Cookie。
      if (cookies != null && _lastInjectedByPlatform[platformId] != cookies) {
        await injectCookieString(
          cookies: cookies,
          domains: IdentityCodeDefaults.cookieDomainsFor(widget.type),
          jsReadableNames: platformId == 'taobao'
              ? kTaobaoJsReadableCookies
              : const {},
        );
        _lastInjectedByPlatform[platformId] = cookies;
      }
    }

    final candidateUrl =
        useFallback && config.fallbackH5Url.isNotEmpty
            ? config.fallbackH5Url
            : config.h5Url;
    final targetUrl = IdentityCodeDefaults.isValidH5Url(candidateUrl)
        ? candidateUrl
        : IdentityCodeDefaults.forType(widget.type).h5Url;

    if (mounted) {
      setState(() {
        _usingFallbackH5 = useFallback;
        _interceptedScheme = false;
        _loadError = null;
        _progress = 10;
      });
    }
    await _controller.loadRequest(Uri.parse(targetUrl));
  }

  /// 若用户在身份码页内完成了登录/SSO 跳转，自动将最新 Cookie 回写保存，下次直接免登
  Future<void> _persistSessionIfLoggedIn(String url) async {
    if (_syncingSession) return;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return;
    final host = uri.host.toLowerCase();
    final lowerUrl = url.toLowerCase();

    // 停留在登录页或风控验证页时不采集
    if (host.contains('login.') ||
        host.contains('passport.') ||
        lowerUrl.contains('/login')) {
      return;
    }

    final platformId = widget.type.authPlatformId;
    final trusted = platformId == 'taobao'
        ? (host.endsWith('taobao.com') ||
            host.endsWith('tmall.com') ||
            host.endsWith('cainiao.com'))
        : (host.endsWith('pinduoduo.com') ||
            host.endsWith('pinduoduo.net') ||
            host.endsWith('yangkeduo.com'));
    if (!trusted) return;

    _syncingSession = true;
    try {
      final authStore = PlatformAuthStore();
      final merged = <String, String>{};

      // 先铺底已有 Cookie，再用 WebView 最新 Cookie 覆盖更新字段
      final existing = authStore.getCookies(platformId) ?? '';
      for (final part in existing.split(';')) {
        final idx = part.indexOf('=');
        if (idx <= 0) continue;
        final k = part.substring(0, idx).trim();
        final v = part.substring(idx + 1).trim();
        if (k.isNotEmpty && v.isNotEmpty) merged[k] = v;
      }

      // 1) 从原生 CookieManager 读取（含 HttpOnly 会话凭证）
      final cookieManager = WebViewCookieManager();
      final hostsToRead = platformId == 'taobao'
          ? const [
              'https://pages-fast.m.taobao.com',
              'https://market.m.taobao.com',
              'https://h5api.m.taobao.com',
              'https://h5.m.taobao.com',
              'https://main.m.taobao.com',
              'https://taobao.com',
              'https://cainiao.com',
            ]
          : const [
              'https://m.pinduoduo.net',
              'https://mobile.yangkeduo.com',
              'https://mobile.pinduoduo.com',
            ];

      for (final h in hostsToRead) {
        try {
          final list = await cookieManager.getCookies(domain: Uri.parse(h));
          for (final c in list) {
            if (c.name.isNotEmpty && c.value.isNotEmpty) {
              merged[c.name] = c.value;
            }
          }
        } catch (_) {}
      }

      // 2) 补充 document.cookie 中的前端令牌（如最新轮换后的 _m_h5_tk）
      try {
        final rawObj =
            await _controller.runJavaScriptReturningResult('document.cookie || ""');
        var raw = rawObj.toString();
        if (raw.startsWith('"') && raw.endsWith('"')) {
          raw = raw.substring(1, raw.length - 1);
        }
        for (final part in raw.split(';')) {
          final idx = part.indexOf('=');
          if (idx <= 0) continue;
          final k = part.substring(0, idx).trim();
          final v = part.substring(idx + 1).trim();
          if (k.isNotEmpty && v.isNotEmpty) merged[k] = v;
        }
      } catch (_) {}

      final hasValidSession = platformId == 'taobao'
          ? (merged.containsKey('cookie2') ||
              merged.containsKey('unb') ||
              merged.containsKey('_m_h5_tk'))
          : (merged.containsKey('PDDAccessToken') ||
              merged.containsKey('pdd_user_id'));
      if (!hasValidSession) return;

      final serialized =
          merged.entries.map((e) => '${e.key}=${e.value}').join('; ');
      if (serialized == existing) return;

      if (authStore.isBound(platformId) && !authStore.isExpired(platformId)) {
        await authStore.refreshCookiesInPlace(platformId, serialized);
      } else {
        await authStore.saveCookies(platformId, serialized);
      }
      _lastInjectedByPlatform[platformId] = serialized;
      if (mounted) {
        ref.invalidate(platformAuthStatusProvider);
      }
    } catch (_) {
    } finally {
      _syncingSession = false;
    }
  }

  Future<void> _fallbackToOfficialApp() async {
    HapticFeedback.mediumImpact();
    final route = ref.read(identityCodeConfigProvider).routeFor(widget.type);
    final ok = await IdentityCodeLauncher.launchDeepLink(route.deepLink);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('未能唤起官方客户端，请确认已安装对应官方 App'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = ref.watch(identityCodeConfigProvider).routeFor(widget.type);
    final isBound = PlatformAuthStore().isBound(widget.type.authPlatformId);

    return Scaffold(
      backgroundColor: ArchiveDesign.bgOf(context),
      appBar: AppBar(
        backgroundColor: ArchiveDesign.surfaceOf(context),
        foregroundColor: ArchiveDesign.inkOf(context),
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.type.displayName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              _usingFallbackH5 ? '备用 H5 通道' : widget.type.archiveCode,
              style: ArchiveDesign.codeStyle(context),
            ),
          ],
        ),
        actions: [
          if (route.fallbackH5Url.isNotEmpty)
            IconButton(
              tooltip: _usingFallbackH5 ? '切回主 H5 地址' : '切换备用 H5 地址',
              icon: const Icon(Icons.swap_horiz_rounded, size: 20),
              onPressed: () =>
                  _prepareAndLoad(useFallback: !_usingFallbackH5),
            ),
          IconButton(
            tooltip: '刷新页面',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: () => _controller.reload(),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _fallbackToOfficialApp,
              style: TextButton.styleFrom(
                foregroundColor: ArchiveDesign.constructivistRed,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text(
                '跳官方App',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
        bottom: _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  value: _progress / 100.0,
                  minHeight: 2,
                  color: ArchiveDesign.constructivistRed,
                  backgroundColor: ArchiveDesign.hairlineOf(context),
                ),
              )
            : PreferredSize(
                preferredSize: const Size.fromHeight(0.6),
                child: Container(
                  height: 0.6,
                  color: ArchiveDesign.hairlineOf(context),
                ),
              ),
      ),
      body: Column(
        children: [
          if (!isBound || _interceptedScheme || _loadError != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: ArchiveDesign.sunkenOf(context),
                border: Border(
                  bottom: BorderSide(
                    color: ArchiveDesign.hairlineOf(context),
                    width: 0.6,
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: ArchiveDesign.constructivistRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _loadError != null
                          ? '页面加载异常（$_loadError），可切换备用链接或降级唤起官方 App'
                          : (_interceptedScheme
                              ? '官方页面尝试唤醒客户端，已留在当前页；若需跳转官方可点右侧「跳官方App」'
                              : '首次登录成功后会自动保存会话，后续点击身份码无需再次登录'),
                      style: TextStyle(
                        fontSize: 12,
                        color: ArchiveDesign.inkOf(context),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _fallbackToOfficialApp,
                    child: const Text(
                      '唤起官方',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: WebViewWidget(controller: _controller),
          ),
        ],
      ),
    );
  }
}
