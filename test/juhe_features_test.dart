import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickup_app/core/engine/timeline_view.dart';
import 'package:pickup_app/core/models/identity_code.dart';
import 'package:pickup_app/core/models/manual_tracking.dart';
import 'package:pickup_app/core/models/package.dart';
import 'package:pickup_app/core/models/package_status.dart';
import 'package:pickup_app/core/parser/local_pickup_parser.dart';
import 'package:pickup_app/platform/connectors/jd_delivery_filter.dart';
import 'package:pickup_app/platform/connectors/jd_trace_parser.dart';
import 'package:pickup_app/platform/local_capture/local_capture_bridge.dart';
import 'package:pickup_app/platform/services/waybill_query_service.dart';
import 'package:pickup_app/platform/storage/identity_code_config_store.dart';
import 'package:pickup_app/platform/storage/local_pickup_store.dart';
import 'package:pickup_app/platform/storage/manual_tracking_store.dart';
import 'package:pickup_app/platform/webview/platform_cookie.dart';
import 'package:pickup_app/ui/providers/local_capture_provider.dart';
import 'package:pickup_app/ui/providers/package_provider.dart';
import 'package:pickup_app/ui/providers/platform_auth_status_provider.dart';
import 'package:pickup_app/ui/screens/identity_code/identity_code_screen.dart';
import 'package:pickup_app/ui/screens/tracking/tracking_screen.dart';

class _FakePackageList extends PackageListNotifier {
  _FakePackageList(List<Package> initial) {
    state = initial;
  }
}

class _FakeBridge extends LocalCaptureBridge {
  @override
  Future<CapturePermissionStatus> getPermissionStatus() async =>
      const CapturePermissionStatus(
        smsGranted: true,
        notificationListenerEnabled: true,
      );

  @override
  Future<void> setCapturePrefs({
    required bool smsEnabled,
    required bool notifEnabled,
  }) async {}

  @override
  Future<List<RawCaptureEvent>> drainPendingCaptures() async => const [];

  @override
  Stream<RawCaptureEvent> liveEvents() => const Stream.empty();
}

void main() {
  group('LocalPickupParser 免 Root 本地取件码解析引擎', () {
    test('解析顺丰上门派送签收码与运单号', () {
      final r = LocalPickupParser.parse(
        '【顺丰速运】您的快件SF1428579012345正在派送，签收码：839214，请凭码签收。',
      );
      expect(r, isNotNull);
      expect(r!.pickupCode, '839214');
      expect(r.courier, CourierType.sf);
      expect(r.platformCode, 'sf');
      expect(r.sourceTag, '顺丰');
      expect(r.trackingNumber, 'SF1428579012345');
      expect(r.trackingTail, '2345');
    });

    test('解析丰巢快递柜取件码、柜点地址与滞留提醒', () {
      final r = LocalPickupParser.parse(
        '【丰巢】您的顺丰包裹已存入阳光小区南门丰巢智能柜，凭取件码 74829106 取件，即将超时滞留请尽快取走。',
      );
      expect(r, isNotNull);
      expect(r!.pickupCode, '74829106');
      expect(r.platformCode, 'fcbox');
      expect(r.sourceTag, '丰巢');
      expect(r.isOverdueWarning, isTrue);
      expect(r.stationName, contains('丰巢'));
    });

    test('解析菜鸟驿站货架码并自动绑定菜鸟身份码', () {
      final r = LocalPickupParser.parse(
        '【菜鸟驿站】您的圆通包裹（尾号6618）已到达青柠花园北门店菜鸟驿站，取件码16-2-4088。',
      );
      expect(r, isNotNull);
      expect(r!.pickupCode, '16-2-4088');
      expect(r.courier, CourierType.yt);
      expect(r.trackingTail, '6618');
      expect(r.identityCodeType, IdentityCodeType.cainiao);
    });

    test('解析多多驿站取件码并自动绑定拼多多身份码', () {
      final r = LocalPickupParser.parse(
        '【多多驿站】您的极兔包裹已到达星辰路18号多多驿站，请凭取件码 5-3-109 领取。',
      );
      expect(r, isNotNull);
      expect(r!.pickupCode, '5-3-109');
      expect(r.platformCode, 'pdd_station');
      expect(r.identityCodeType, IdentityCodeType.pinduoduo);
    });

    test('过滤非快递短信（银行登录验证码、外卖取餐码）', () {
      expect(
        LocalPickupParser.parse('【某银行】您的登录验证码为482910，切勿泄露给他人。'),
        isNull,
      );
      expect(
        LocalPickupParser.parse('【美团外卖】您的外卖餐品已送达，取餐码8891，祝用餐愉快。'),
        isNull,
      );
    });

    test('支持用户自定义正则规则适配地方小驿站', () {
      const rule = CustomPickupRule(
        id: 'r1',
        name: '幸福门卫室',
        keyword: '幸福门卫室',
        codePattern: r'编号([A-Z]\d{3})',
        stationPattern: r'(幸福门卫室)',
        sourceTag: '小区门卫',
      );
      final r = LocalPickupParser.parse(
        '您的快递已放幸福门卫室，编号B402，请下班顺路领取。',
        customRules: const [rule],
      );
      expect(r, isNotNull);
      expect(r!.pickupCode, 'B402');
      expect(r.stationName, '幸福门卫室');
      expect(r.sourceTag, '小区门卫');
    });
  });

  group('IdentityCode 归属识别与路由', () {
    test('跨平台投递：淘宝订单投到多多驿站时优先关联拼多多身份码', () {
      final type = inferIdentityCodeType(
        stationName: '碧桂园东门多多驿站',
        platform: 'taobao',
      );
      expect(type, IdentityCodeType.pinduoduo);
    });

    test('菜鸟驿站自动关联菜鸟身份码', () {
      final type = inferIdentityCodeType(
        description: '快件已由【菜鸟驿站】代收，凭取件码领取',
        platform: 'jd',
      );
      expect(type, IdentityCodeType.cainiao);
    });

    test('分平台默认打开模式与安全链接白名单：拼多多默认直跳官方App，淘宝/菜鸟内置直开', () {
      expect(
        IdentityCodeDefaults.defaultOpenModeFor(IdentityCodeType.taobao),
        IdentityOpenMode.webViewFirst,
      );
      expect(
        IdentityCodeDefaults.defaultOpenModeFor(IdentityCodeType.cainiao),
        IdentityOpenMode.webViewFirst,
      );
      expect(
        IdentityCodeDefaults.defaultOpenModeFor(IdentityCodeType.pinduoduo),
        IdentityOpenMode.deepLinkDirect,
      );
      // 淘宝 JS 签名令牌必须放行 JS 可读，避免每次打开身份码要求重登；核心 cookie2 保留 HttpOnly
      expect(kTaobaoJsReadableCookies.contains('_m_h5_tk'), isTrue);
      expect(kTaobaoJsReadableCookies.contains('_tb_token_'), isTrue);
      expect(kTaobaoJsReadableCookies.contains('cookie2'), isFalse);

      // 安全链接校验
      expect(IdentityCodeDefaults.isValidH5Url('https://pages-fast.m.taobao.com/a'), isTrue);
      expect(IdentityCodeDefaults.isValidH5Url('http://pages-fast.m.taobao.com/a'), isFalse);
      expect(IdentityCodeDefaults.isValidH5Url('javascript:alert(1)'), isFalse);
      expect(IdentityCodeDefaults.isAllowedDeepLink('pinduoduo://com.xunmeng.pinduoduo/mdkd/package'), isTrue);
      expect(IdentityCodeDefaults.isAllowedDeepLink('cainiao://router/station_code'), isTrue);
      expect(IdentityCodeDefaults.isAllowedDeepLink('tel:10086'), isFalse);
    });

    test('本地短信摘要自动脱敏手机号', () {
      final r = LocalPickupParser.parse(
        '【顺丰速运】快件已到达，取件码：445566，快递员电话13812345678。',
      );
      expect(r, isNotNull);
      expect(r!.snippet, contains('138****5678'));
      expect(r.snippet, isNot(contains('13812345678')));
    });
  });

  group('京东历史/在途物流轨迹解析增强', () {
    test('parseJdLogisticsPayload 兼容新版 data.traceList 与 JSONP 包裹', () {
      const jsonp = 'jdCallback({"code":"0","data":{"waybillCode":"JDVA1234567890",'
          '"carrierName":"京东快递","recvAddr":"北京市朝阳区测试路1号",'
          '"traceList":['
          '{"opeTitle":"已签收","opeRemark":"您的快件已由本人签收","msgTime":"2026-11-24 15:20:00"},'
          '{"opeTitle":"运输中","opeRemark":"快件已发往北京分拣中心","msgTime":"2026-11-23 09:10:00"}'
          ']}})';
      final parsed = parseJdLogisticsPayload(jsonp);
      expect(parsed, isNotNull);
      expect(parsed!.trackingNumber, 'JDVA1234567890');
      expect(parsed.carrier, '京东快递');
      expect(parsed.timelineNodes.length, 2);
      expect(parsed.timelineNodes.first['text'], contains('签收'));
    });

    test('parseJdDomTimeline 支持京东新版短日期 MM-DD HH:mm 与同行格式', () {
      const dom = '''
11-25 14:30 您的快件已由快递员投递至丰巢智能柜
11-24 08:15
快件已到达北京亦庄分拣中心
11月23日 19:00
快件已从上海仓库出库发往北京
''';
      final nodes = parseJdDomTimeline(dom, now: DateTime(2026, 11, 28));
      expect(nodes.length, 3);
      expect(nodes[0]['text'], contains('丰巢智能柜'));
      expect(nodes[1]['text'], contains('亦庄分拣中心'));
      expect(nodes[2]['text'], contains('上海仓库'));
    });

    test('京东近期已完成实物订单不再被误过滤，虚拟充值单仍被过滤', () {
      expect(
        isJdCourierDelivery({
          'orderId': '3001',
          'orderStatusName': 'Accomplish',
          'wareInfoList': [
            {'wareName': '罗技机械键盘', 'imageUrl': 'https://img.jd.com/n1/a.jpg'},
          ],
        }),
        isTrue,
      );
      expect(
        isJdCourierDelivery({
          'orderId': '3002',
          'orderStatusName': 'Accomplish',
          'wareInfoList': [
            {'wareName': '中国移动100元话费充值'},
          ],
        }),
        isFalse,
      );
    });

    test('已签收包裹的 displayLocation 不再误显示「运输途中」', () {
      final signedNoStation = Package(
        id: 'TB_999',
        trackingNumber: 'YT123456',
        courier: CourierType.yt,
        urgency: UrgencyLevel.low,
        status: PackageStatus.pickedUp,
        addedAt: DateTime(2026, 9, 9),
      );
      expect(signedNoStation.displayLocation, '已取件');

      final signedWithStation = signedNoStation.copyWith(stationName: '青柠花园菜鸟驿站');
      expect(signedWithStation.displayLocation, '青柠花园菜鸟驿站');
    });
  });

  group('跨模块融合与独立单号查件存储', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('juhe_features_test');
      Hive.init(tempDir.path);
      await IdentityCodeConfigStore.initialize();
      await ManualTrackingStore.initialize();
      await LocalPickupStore.initialize();
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('本地短信智能融合：命中已有电商包裹时不重复建卡；独立顺丰件生成置顶散件卡', () async {
      final existingPkg = Package(
        id: 'TB_1001',
        trackingNumber: 'YT99887766551234',
        courier: CourierType.yt,
        urgency: UrgencyLevel.normal,
        status: PackageStatus.delivering,
        addedAt: DateTime(2026, 11, 20),
        goodsName: '机械键盘',
        platform: 'taobao',
      );

      final container = ProviderContainer(
        overrides: [
          packageListProvider.overrideWith((ref) => _FakePackageList([existingPkg])),
          localCaptureProvider.overrideWith(
            (ref) => LocalCaptureNotifier(ref, bridge: _FakeBridge()),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1) 尾号 1234 命中已有淘宝圆通包裹 → 融合取件码，不增加新卡片
      final out1 = await container
          .read(localCaptureProvider.notifier)
          .ingestRawText(
            '【菜鸟驿站】您的圆通快递（尾号1234）已到科技园菜鸟驿站，取件码8-1-204。',
          );
      expect(out1.mergedIntoExistingPackage, isTrue);
      expect(out1.createdStandalonePackage, isFalse);
      final after1 = container.read(packageListProvider);
      expect(after1.length, 1);
      expect(after1.first.pickupCode, '8-1-204');
      expect(after1.first.status, PackageStatus.arrived);

      // 2) 独立顺丰散件短信 → 新建带 sf 标识的待取件卡片
      final out2 = await container
          .read(localCaptureProvider.notifier)
          .ingestRawText(
            '【顺丰速运】快件SF9001122334455已到达顺丰合作点，取件码：654321。',
          );
      expect(out2.createdStandalonePackage, isTrue);
      final after2 = container.read(packageListProvider);
      expect(after2.length, 2);
      expect(after2.last.platform, 'sf');
      expect(after2.last.pickupCode, '654321');
    });

    test('单号查件自动匹配本地取件码并保留手工身份码绑定', () {
      final item = ManualTrackingItem(
        id: 'M_1',
        trackingNumber: 'SF1234567899876',
        courier: CourierType.sf,
        remark: '朋友寄的文件',
        boundIdentityCode: IdentityCodeType.pinduoduo,
        identityCodeManuallySet: true,
        addedAt: DateTime(2026, 11, 25),
      );
      final local = LocalPickupParser.parse(
        '【顺丰速运】单号尾号9876已到达菜鸟驿站，取件码3-1-909。',
      )!;
      final hit = WaybillQueryService.matchLocalRecordForTracking(
        trackingNumber: item.trackingNumber,
        courier: item.courier,
        localRecords: [local],
      );
      expect(hit, isNotNull);
      expect(hit!.pickupCode, '3-1-909');

      final updated = WaybillQueryService.applyQueryResult(
        item,
        WaybillQueryResult(
          courier: CourierType.sf,
          status: PackageStatus.arrived,
          pickupCode: hit.pickupCode,
          stationName: hit.stationName,
          inferredIdentityCode: IdentityCodeType.cainiao,
        ),
      );
      expect(updated.pickupCode, '3-1-909');
      // 用户已手工绑定拼多多码，自动推断不得覆盖
      expect(updated.boundIdentityCode, IdentityCodeType.pinduoduo);
    });

    test('单号号段识别：15位77开头正确识别为申通而非中通，德邦/中通/韵达/EMS 正常', () {
      expect(courierFromTrackingNumber('773200000000001'), CourierType.sto);
      expect(courierFromTrackingNumber('777100000000001'), CourierType.sto);
      expect(courierFromTrackingNumber('78800000000001'), CourierType.zto);
      expect(courierFromTrackingNumber('75800000000001'), CourierType.zto);
      expect(courierFromTrackingNumber('680000000000001'), CourierType.zto);
      expect(courierFromTrackingNumber('463000000000001'), CourierType.yd);
      expect(courierFromTrackingNumber('DPK360000000001'), CourierType.db);
      expect(courierFromTrackingNumber('9800000000001'), CourierType.ems);
    });

    test('菜鸟/百度查件解析输出标准 {tag, time, text} 节点且时间轴可正常渲染', () {
      const cainiaoJsonp =
          'mtopjsonp1({"data":{"cpName":"申通快递","traceList":['
          '{"statusName":"待取件","standerdDesc":"快件已到达【阳光小区菜鸟驿站】，请凭取件码12-3-405领取","statusTime":"2026-11-28 10:20:00"},'
          '{"statusName":"运输中","standerdDesc":"快件已离开【杭州转运中心】","statusTime":"2026-11-27 22:10:00"}'
          ']}})';
      final cn = WaybillQueryService.parseCainiaoDetailPayload(cainiaoJsonp);
      expect(cn, isNotNull);
      expect(cn!.courier, CourierType.sto);
      expect(cn.pickupCode, '12-3-405');
      expect(cn.status, PackageStatus.arrived);
      final cnNodes = timelineForDisplay(cn.rawTimelineJson);
      expect(cnNodes.length, 2);
      expect(cnNodes.first.text, contains('12-3-405'));

      final baiduRes = WaybillQueryService.parseBaiduExpressPayload({
        'status': '0',
        'data': {
          'com': 'shentong',
          'company': {'fullname': '申通快递'},
          'info': {
            'state': '0',
            'context': [
              {
                'time': '1764300000',
                'desc': '您的快件已到达【上海转运中心】',
              },
              {
                'time': '1764290000',
                'desc': '快递员已揽收',
              },
            ],
          },
        },
      });
      expect(baiduRes, isNotNull);
      expect(baiduRes!.courier, CourierType.sto);
      final bdNodes = timelineForDisplay(baiduRes.rawTimelineJson);
      expect(bdNodes.length, 2);
      expect(bdNodes.first.text, contains('上海转运中心'));

      // 兼容旧缓存的 {time, desc} 结构并自动升级为 {tag, time, text}
      final legacyItem = ManualTrackingItem(
        id: 'M_LEGACY',
        trackingNumber: '773200000000001',
        courier: CourierType.zto,
        rawTimelineJson: '[{"time":"2026-11-28 10:00","desc":"申通快递已揽收"}]',
        addedAt: DateTime(2026, 11, 28),
      );
      final upgradedNodes =
          timelineForDisplay(legacyItem.toTimelinePackage().rawTimelineJson);
      expect(upgradedNodes.length, 1);
      expect(upgradedNodes.first.text, '申通快递已揽收');

      // 未手工锁定时，刷新结果应自动将误判的中通纠偏为申通
      final corrected = WaybillQueryService.applyQueryResult(legacyItem, baiduRes);
      expect(corrected.courier, CourierType.sto);
      final locked = legacyItem.copyWith(courierManuallySet: true);
      final kept = WaybillQueryService.applyQueryResult(locked, baiduRes);
      expect(kept.courier, CourierType.zto);
    });

    testWidgets('单号查件页正常渲染', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            packageListProvider.overrideWith((ref) => _FakePackageList(const [])),
            localCaptureProvider.overrideWith(
              (ref) => LocalCaptureNotifier(ref, bridge: _FakeBridge()),
            ),
          ],
          child: const MaterialApp(home: TrackingScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('单号查件'), findsOneWidget);
      expect(find.text('查件'), findsOneWidget);
    });

    testWidgets('身份码中心页正常渲染', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            packageListProvider.overrideWith((ref) => _FakePackageList(const [])),
            platformAuthStatusProvider.overrideWith(
              (ref, p) => PlatformAuthStatus.unbound,
            ),
          ],
          child: const MaterialApp(home: IdentityCodeScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('淘宝身份码'), findsOneWidget);
      expect(find.text('菜鸟身份码'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('拼多多账号互踢特别说明'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('拼多多账号互踢特别说明'), findsOneWidget);
    });
  });
}
