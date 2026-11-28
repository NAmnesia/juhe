/// 平台会话 Cookie 注入工具
///
/// 与 `WebViewCookieManager.setCookie` 的差别：原生 `CookieManager.setCookie(url, cookie)`
/// 接受完整的 Cookie 头字符串，可精确控制 `HttpOnly` / `Secure` 属性。
///
/// 注意：淘宝 / 菜鸟 H5 页面中的 MTOP JS SDK 必须通过 `document.cookie` 读取
/// `_m_h5_tk`、`_tb_token_`、`cna` 等前端令牌用于接口签名；若把这些键一刀切设为
/// `HttpOnly`，会导致页面 JS 判定未登录并反复跳回登录页。调用方可通过
/// [jsReadableNames] 精确放行前端必读键，其余核心会话凭证仍保留 `HttpOnly`。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

const MethodChannel _webviewChannel =
    MethodChannel('com.example.pickup_app/webview_hook');

/// 淘宝 / 菜鸟 H5 前端 JS（MTOP SDK / SSO）必须通过 document.cookie 读取的字段
const Set<String> kTaobaoJsReadableCookies = {
  '_m_h5_tk',
  '_tb_token_',
  'cna',
  'lgc',
  'tracknick',
  '_nk_',
  'dnk',
  'isg',
  'tfstk',
  'l',
  'unb',
  'uc1',
  'uc3',
  'uc4',
  'csg',
  'sg',
  'existshop',
  'x5sec',
};

/// 后台 isolate 或测试环境中原生通道不可用时短路跳过，避免重复 IPC 与日志刷屏。
bool _nativeChannelUnavailable = false;

/// 以原生方式写入单条 Cookie（可精确控制 HttpOnly/Secure）
Future<bool> setPlatformCookie({
  required String name,
  required String value,
  required String domain,
  bool httpOnly = true,
  bool secure = true,
  bool flush = true,
}) async {
  if (name.isEmpty || value.isEmpty || domain.isEmpty) return false;
  final host = domain.startsWith('.') ? domain.substring(1) : domain;
  final url = 'https://$host/';
  final cookie = StringBuffer('$name=$value; Path=/; Domain=$domain');
  if (secure) cookie.write('; Secure');
  if (httpOnly) cookie.write('; HttpOnly');

  if (!_nativeChannelUnavailable) {
    try {
      final ok = await _webviewChannel.invokeMethod<bool>('setCookie', {
        'url': url,
        'cookie': cookie.toString(),
        'flush': flush,
      });
      if (ok == true) return true;
    } on MissingPluginException catch (e) {
      _nativeChannelUnavailable = true;
      debugPrint('[Cookie] native channel unavailable, fallback to Dart: $e');
    } catch (e) {
      debugPrint('[Cookie] native setCookie failed, fallback to Dart: $e');
    }
  }

  try {
    await WebViewCookieManager().setCookie(
      WebViewCookie(domain: domain, path: '/', name: name, value: value),
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// 把一整串 `k=v; k2=v2` Cookie 写入指定域名集合。
///
/// [jsReadableNames] 中列出的 Cookie 名会以 `httpOnly: false` 写入，确保前端
/// MTOP/SSO 脚本可通过 `document.cookie` 正常读取；其余键按 [httpOnly] 写入。
Future<void> injectCookieString({
  required String cookies,
  required List<String> domains,
  bool httpOnly = true,
  bool secure = true,
  Set<String> jsReadableNames = const {},
}) async {
  final lowerJsReadable =
      jsReadableNames.map((e) => e.toLowerCase()).toSet();

  for (final part in cookies.split(';')) {
    final idx = part.indexOf('=');
    if (idx <= 0) continue;
    final name = part.substring(0, idx).trim();
    final value = part.substring(idx + 1).trim();
    if (name.isEmpty || value.isEmpty) continue;
    final effectiveHttpOnly =
        httpOnly && !lowerJsReadable.contains(name.toLowerCase());
    for (final domain in domains) {
      await setPlatformCookie(
        name: name,
        value: value,
        domain: domain,
        httpOnly: effectiveHttpOnly,
        secure: secure,
        flush: false,
      );
    }
  }
  if (!_nativeChannelUnavailable) {
    try {
      await _webviewChannel.invokeMethod<bool>('flushCookies');
    } on MissingPluginException {
      _nativeChannelUnavailable = true;
    } catch (e) {
      debugPrint('[Cookie] batch flush failed: $e');
    }
  }
}
