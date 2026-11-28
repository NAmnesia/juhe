/// 全承运商内置网页查件页（京东官查 / 顺丰官查 / 快递100 H5 实时查件）
///
/// 解决公开接口无法校验收件人手机号后四位（如京东/顺丰）或部分单号暂未收录时的可视化兜底查件。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../core/models/package.dart';
import '../../../platform/connectors/jd_trace_parser.dart';
import '../../../platform/services/waybill_query_service.dart';
import '../../../platform/storage/platform_auth_store.dart';
import '../../../platform/webview/platform_cookie.dart';
import '../../archive/archive_design.dart';

class JdWaybillWebScreen extends StatefulWidget {
  final String trackingNumber;
  final CourierType courier;

  const JdWaybillWebScreen({
    super.key,
    required this.trackingNumber,
    this.courier = CourierType.jd,
  });

  static Future<void> open(
    BuildContext context,
    String trackingNumber, {
    CourierType courier = CourierType.jd,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JdWaybillWebScreen(
          trackingNumber: trackingNumber,
          courier: courier,
        ),
      ),
    );
  }

  @override
  State<JdWaybillWebScreen> createState() => _JdWaybillWebScreenState();
}

class _JdWaybillWebScreenState extends State<JdWaybillWebScreen> {
  static const _mobileUa =
      'Mozilla/5.0 (Linux; Android 14; 25102RKBEC Build/UP1A.231005.007) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  late final WebViewController _controller;
  int _progress = 0;
  bool _useBackupChannel = false;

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
        onNavigationRequest: (req) {
          final lower = req.url.toLowerCase();
          if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ),
    );

    unawaited(_injectAndLoad());
  }

  String _primaryUrl() {
    final tn = Uri.encodeComponent(widget.trackingNumber.trim());
    if (widget.courier == CourierType.jd) {
      return 'https://www.jdl.com/orderSearch?waybillCodes=$tn';
    }
    if (widget.courier == CourierType.sf) {
      return 'https://www.sf-express.com/chn/sc/dynamic_function/waybill/#search/bill-number/$tn';
    }
    final com = WaybillQueryService.courierToComCode(widget.courier);
    if (com != null && com.isNotEmpty) {
      return 'https://m.kuaidi100.com/result.jsp?nu=$tn&com=$com';
    }
    return 'https://m.kuaidi100.com/result.jsp?nu=$tn';
  }

  String _backupUrl() {
    final tn = Uri.encodeComponent(widget.trackingNumber.trim());
    final com = WaybillQueryService.courierToComCode(widget.courier);
    if (widget.courier == CourierType.jd || widget.courier == CourierType.sf) {
      return com != null
          ? 'https://m.kuaidi100.com/result.jsp?nu=$tn&com=$com'
          : 'https://m.kuaidi100.com/result.jsp?nu=$tn';
    }
    return 'https://www.baidu.com/s?wd=${Uri.encodeComponent('${widget.courier.displayName} ${widget.trackingNumber.trim()}')}';
  }

  String get _pageTitle {
    if (widget.courier == CourierType.jd) return '京东物流官方查件';
    if (widget.courier == CourierType.sf) return '顺丰速运官方查件';
    if (widget.courier != CourierType.other) {
      return '${widget.courier.displayName}网页查件';
    }
    return '快递网页查件';
  }

  String get _bannerHint {
    if (widget.courier == CourierType.jd) {
      return '京东物流加密单号需在官方页校验收件人手机号后四位后查看完整轨迹与自提码';
    }
    if (widget.courier == CourierType.sf) {
      return '顺丰加密单号需在页面校验收件人手机号后四位后查看完整轨迹与签收码';
    }
    return '已自动带入单号实时查询；若该承运商要求校验手机尾号，可在页面内直接输入查看';
  }

  Future<void> _injectAndLoad() async {
    if (widget.courier == CourierType.jd) {
      final cookies = PlatformAuthStore().getCookies('jd');
      if (cookies != null && cookies.trim().isNotEmpty) {
        await injectCookieString(
          cookies: cookies,
          domains: const [
            '.jd.com',
            '.jdl.com',
            'www.jdl.com',
            'm.jdl.com',
            'trade.m.jd.com',
            'wqs.jd.com',
          ],
          jsReadableNames: kJdJsReadableCookies,
        );
      }
    }
    final url = _useBackupChannel ? _backupUrl() : _primaryUrl();
    await _controller.loadRequest(Uri.parse(url));
  }

  @override
  Widget build(BuildContext context) {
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
              _pageTitle,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            Text(
              _useBackupChannel
                  ? '${widget.trackingNumber} · 备用通道'
                  : widget.trackingNumber,
              style: ArchiveDesign.codeStyle(context),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _useBackupChannel ? '切回主查件通道' : '切换备用查件通道',
            icon: const Icon(Icons.swap_horiz_rounded, size: 20),
            onPressed: () {
              setState(() => _useBackupChannel = !_useBackupChannel);
              unawaited(_injectAndLoad());
            },
          ),
          IconButton(
            tooltip: '复制单号',
            icon: const Icon(Icons.copy_rounded, size: 19),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: widget.trackingNumber));
              HapticFeedback.selectionClick();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('已复制快递运单号'),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: () => _controller.reload(),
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
            : null,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: ArchiveDesign.sunkenOf(context),
            child: Text(
              _bannerHint,
              style: TextStyle(
                fontSize: 11.5,
                color: ArchiveDesign.mutedOf(context),
              ),
            ),
          ),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}
