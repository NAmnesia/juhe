/// 多源单号查件服务
///
/// 优先级：
/// 1. 已同步电商包裹零网络复用；
/// 2. 在线承运商智能识别（快递100号段库 `autoComNum`）+ 本地规则修正（避免 15 位 77 开头申通误判中通）；
/// 3. 菜鸟通道（复用已登录淘宝态）：调用 `mtop.cnwireless.cnlogisticdetailservice.wapquerylogisticpackagebymailno`
///    并交叉匹配 `mtop.cainiao.pickup.plus.queryMultiStaPackages4Xy` 本人待取件列表；
/// 4. 公开实时轨迹通道：百度快递查询 API（自动携带 Cookie 与 `tokenV2`，按候选承运商依次尝试，杜绝死链与假数据）；
/// 5. 本地短信/通知解析库回填（按运单号、尾号后四位、承运商或驿站名自动补全明文取件码）；
/// 6. 自动识别所属驿站并绑定对应的身份码类型（菜鸟/淘宝/拼多多）。
///
/// 注意：全部时间轴节点统一输出 `{tag, time, text}` 协议格式（北京时间 `yyyy-MM-dd HH:mm:ss`），
/// 确保 [LogisticsStatusEngine] 与 [TrackingTimeline] 正常推导状态和渲染完整轨迹。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/engine/logistics_status_engine.dart';
import '../../core/models/identity_code.dart';
import '../../core/models/manual_tracking.dart';
import '../../core/models/package.dart';
import '../../core/models/package_status.dart';
import '../../core/parser/local_pickup_parser.dart';
import '../../core/parser/pickup_point_name.dart';
import '../../core/parser/trace_time.dart';
import '../connectors/taobao_connector.dart';
import '../storage/platform_auth_store.dart';

class WaybillQueryResult {
  final CourierType courier;
  final PackageStatus status;
  final String pickupCode;
  final String stationName;
  final String location;
  final String latestDescription;
  final String? rawTimelineJson;
  final String sourceHint;
  final IdentityCodeType? inferredIdentityCode;

  const WaybillQueryResult({
    required this.courier,
    required this.status,
    this.pickupCode = '',
    this.stationName = '',
    this.location = '',
    this.latestDescription = '',
    this.rawTimelineJson,
    this.sourceHint = '本地识别',
    this.inferredIdentityCode,
  });
}

class _BaiduSession {
  final String tokenV2;
  final String cookieHeader;
  final DateTime fetchedAt;

  const _BaiduSession({
    required this.tokenV2,
    required this.cookieHeader,
    required this.fetchedAt,
  });

  bool get isFresh =>
      DateTime.now().difference(fetchedAt) < const Duration(minutes: 8);
}

class WaybillQueryService {
  static const _appKey = '12574478';
  static const _ua =
      'Mozilla/5.0 (Linux; Android 14; 25102RKBEC Build/UP1A.231005.007) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';
  static final RegExp _mtopTkExtractReg = RegExp(r'_m_h5_tk=([^;]+)');
  static final RegExp _mtopTkEncExtractReg = RegExp(r'_m_h5_tk_enc=([^;]+)');
  static final RegExp _mtopTkHasReg = RegExp(r'(^|;\s*)_m_h5_tk=');
  static final RegExp _mtopTkReplaceReg = RegExp(r'(^|;\s*)_m_h5_tk=[^;]*');
  static final RegExp _mtopTkEncReplaceReg =
      RegExp(r'(^|;\s*)_m_h5_tk_enc=[^;]*');
  static final RegExp _shelfCodeReg = RegExp(r'^\d{1,3}-\d{1,3}-\d{2,5}$');
  static final RegExp _shortCodeReg = RegExp(r'^(?=.*\d)[A-Za-z0-9\-]{3,12}$');
  static final RegExp _phoneReg = RegExp(r'^1[3-9]\d{9}$');
  static final RegExp _pickupCodeTextReg = RegExp(
    r'(?:取件码|取货码|签收码|提货码)[为是:：\s【\[]*([A-Za-z0-9\-]{3,14})',
  );
  static final RegExp _baiduTokenReg =
      RegExp(r'tokenV2=([A-Za-z0-9_=%\-\.+]+)');
  static final RegExp _setCookiePairReg =
      RegExp(r'(?:^|,\s*)([A-Za-z0-9_\-]+)=([^;\r\n,]+)');

  static _BaiduSession? _baiduSessionCache;

  final PlatformAuthStore _authStore;
  final http.Client Function() _clientFactory;

  WaybillQueryService({
    PlatformAuthStore? authStore,
    http.Client Function()? clientFactory,
  })  : _authStore = authStore ?? PlatformAuthStore(),
        _clientFactory = clientFactory ?? http.Client.new;

  /// 将承运商枚举转为标准快递100/百度快递公司编码
  static String? courierToComCode(CourierType courier) {
    switch (courier) {
      case CourierType.sf:
        return 'shunfeng';
      case CourierType.jd:
        return 'jd';
      case CourierType.zto:
        return 'zhongtong';
      case CourierType.yd:
        return 'yunda';
      case CourierType.yt:
        return 'yuantong';
      case CourierType.sto:
        return 'shentong';
      case CourierType.ems:
        return 'ems';
      case CourierType.jt:
        return 'jtexpress';
      case CourierType.db:
        return 'debangwuliu';
      case CourierType.best:
        return 'huitongkuaidi';
      case CourierType.other:
        return null;
    }
  }

  /// 将快递公司编码（快递100 / 百度 / 菜鸟）映射为 [CourierType]
  static CourierType courierFromComCode(String comCode) {
    switch (comCode.trim().toLowerCase()) {
      case 'shunfeng':
      case 'sf':
        return CourierType.sf;
      case 'jd':
      case 'jdl':
        return CourierType.jd;
      case 'zhongtong':
      case 'zto':
        return CourierType.zto;
      case 'yunda':
      case 'yd':
        return CourierType.yd;
      case 'yuantong':
      case 'yto':
        return CourierType.yt;
      case 'shentong':
      case 'sto':
        return CourierType.sto;
      case 'ems':
      case 'postb':
      case 'youzhengguonei':
      case 'youzhengbk':
        return CourierType.ems;
      case 'jtexpress':
      case 'jtsd':
      case 'jitu':
        return CourierType.jt;
      case 'debangwuliu':
      case 'debangkuaidi':
      case 'dbkd':
        return CourierType.db;
      case 'huitongkuaidi':
      case 'htky':
      case 'best':
        return CourierType.best;
      default:
        return courierFromName(comCode);
    }
  }

  /// 将承运商枚举转为菜鸟 MTOP `cpCode`
  static String? courierToCainiaoCpCode(CourierType courier) {
    switch (courier) {
      case CourierType.sf:
        return 'SF';
      case CourierType.jd:
        return 'JD';
      case CourierType.zto:
        return 'ZTO';
      case CourierType.yd:
        return 'YUNDA';
      case CourierType.yt:
        return 'YTO';
      case CourierType.sto:
        return 'STO';
      case CourierType.ems:
        return 'POSTB';
      case CourierType.jt:
        return 'JTSD';
      case CourierType.db:
        return 'DBKD';
      case CourierType.best:
        return 'HTKY';
      case CourierType.other:
        return null;
    }
  }

  /// 多源查询运单轨迹、明文取件码与驿站归属
  Future<WaybillQueryResult> query({
    required String trackingNumber,
    CourierType initialCourier = CourierType.other,
    bool courierLockedByUser = false,
    List<ParsedPickupRecord> localRecords = const [],
    List<Package> syncedPackages = const [],
  }) async {
    final tn = trackingNumber.trim().toUpperCase();
    final guessedByPrefix = courierFromTrackingNumber(tn);
    var courier = courierLockedByUser
        ? initialCourier
        : (guessedByPrefix != CourierType.other
            ? guessedByPrefix
            : initialCourier);
    var status = PackageStatus.transit;
    var pickupCode = '';
    var stationName = '';
    var location = '';
    var latestDescription = '';
    String? rawTimelineJson;
    final sources = <String>[];

    // 1. 先检查已有电商同步包裹里是否恰好有同运单号（零网络即时复用）
    for (final pkg in syncedPackages) {
      if (pkg.trackingNumber.trim().toUpperCase() == tn) {
        if (!courierLockedByUser && pkg.effectiveCourier != CourierType.other) {
          courier = pkg.effectiveCourier;
        }
        if (pkg.pickupCode.isNotEmpty) pickupCode = pkg.pickupCode;
        if ((pkg.stationName ?? '').isNotEmpty) stationName = pkg.stationName!;
        if (pkg.location.isNotEmpty) location = pkg.location;
        if (pkg.description.isNotEmpty) latestDescription = pkg.description;
        if ((pkg.rawTimelineJson ?? '').isNotEmpty) {
          rawTimelineJson =
              ManualTrackingItem.normalizeTimelineJson(pkg.rawTimelineJson);
        }
        status = pkg.status;
        sources.add('已同步数据');
        break;
      }
    }

    final taobaoCookies = _authStore.getCookies('taobao');
    final client = _clientFactory();
    try {
      // 2. 在线承运商号段智能识别（快递100号段库极准，可在未手工锁定时纠偏如 77 开头申通）
      final autoCandidates = await _detectCarrierCandidates(client, tn);
      if (!courierLockedByUser && autoCandidates.isNotEmpty) {
        final topDetected = courierFromComCode(autoCandidates.first);
        if (topDetected != CourierType.other) {
          courier = topDetected;
        }
      }

      // 3. 淘宝/菜鸟通道：已登录淘宝态下优先查菜鸟按单号接口 + 菜鸟多驿站待取列表
      if (taobaoCookies != null && taobaoCookies.trim().isNotEmpty) {
        final cnDetail = await _queryCainiaoDetail(
          client,
          taobaoCookies,
          tn,
          cpCodeHint: courierToCainiaoCpCode(courier),
        );
        if (cnDetail != null) {
          if (!courierLockedByUser && cnDetail.courier != CourierType.other) {
            courier = cnDetail.courier;
          }
          if (cnDetail.pickupCode.isNotEmpty) pickupCode = cnDetail.pickupCode;
          if (cnDetail.stationName.isNotEmpty) {
            stationName = cnDetail.stationName;
          }
          if (cnDetail.latestDescription.isNotEmpty) {
            latestDescription = cnDetail.latestDescription;
          }
          if (cnDetail.rawTimelineJson != null &&
              cnDetail.rawTimelineJson!.isNotEmpty) {
            rawTimelineJson = cnDetail.rawTimelineJson;
          }
          status = cnDetail.status;
          sources.add('菜鸟接口');
        }

        // 若单号详情未直接带出货架码，再交叉匹配菜鸟多驿站待取列表
        if (pickupCode.isEmpty) {
          final stationHit =
              await _matchCainiaoStationList(client, taobaoCookies, tn);
          if (stationHit != null) {
            pickupCode = stationHit.pickupCode;
            if (stationHit.stationName.isNotEmpty) {
              stationName = stationHit.stationName;
            }
            if (!courierLockedByUser &&
                stationHit.courier != CourierType.other) {
              courier = stationHit.courier;
            }
            status = PackageStatus.arrived;
            sources.add('菜鸟驿站列表');
          }
        }
      }

      // 4. 若仍无完整轨迹，走百度快递实时查询通道（按候选承运商依次尝试）
      if (rawTimelineJson == null || rawTimelineJson.isEmpty) {
        final orderedComCodes = _buildCandidateComCodes(
          autoCandidates: autoCandidates,
          primaryCourier: courier,
          lockedByUser: courierLockedByUser,
        );
        final pub = await _queryBaiduExpress(
          client,
          tn,
          candidateComCodes: orderedComCodes,
        );
        if (pub != null) {
          if (!courierLockedByUser && pub.courier != CourierType.other) {
            courier = pub.courier;
          }
          if (pub.latestDescription.isNotEmpty) {
            latestDescription = pub.latestDescription;
          }
          if (pub.rawTimelineJson != null && pub.rawTimelineJson!.isNotEmpty) {
            rawTimelineJson = pub.rawTimelineJson;
          }
          if (pub.pickupCode.isNotEmpty && pickupCode.isEmpty) {
            pickupCode = pub.pickupCode;
          }
          if (pub.stationName.isNotEmpty && stationName.isEmpty) {
            stationName = pub.stationName;
          }
          if (pickupCode.isEmpty) {
            status = pub.status;
          } else if (!pub.status.isCompleted) {
            status = PackageStatus.arrived;
          } else {
            status = pub.status;
          }
          sources.add('实时轨迹');
        }
      }
    } catch (e) {
      debugPrint('[WaybillQueryService] network query error: ${e.runtimeType}');
    } finally {
      client.close();
    }

    // 5. 本地短信 / 通知栏取件码库自动回填（按完整单号 / 后四位 / 承运商+驿站名）
    final matchedLocal = matchLocalRecordForTracking(
      trackingNumber: tn,
      courier: courier,
      stationName: stationName,
      localRecords: localRecords,
    );
    if (matchedLocal != null) {
      if (pickupCode.isEmpty ||
          (_shelfCodeReg.hasMatch(matchedLocal.pickupCode) &&
              !_shelfCodeReg.hasMatch(pickupCode))) {
        pickupCode = matchedLocal.pickupCode;
      }
      if (stationName.isEmpty && matchedLocal.stationName.isNotEmpty) {
        stationName = matchedLocal.stationName;
      }
      if (!courierLockedByUser &&
          courier == CourierType.other &&
          matchedLocal.courier != CourierType.other) {
        courier = matchedLocal.courier;
      }
      if (!status.isCompleted) {
        status = PackageStatus.arrived;
      }
      if (latestDescription.isEmpty && matchedLocal.snippet.isNotEmpty) {
        latestDescription = matchedLocal.snippet;
      }
      sources.add('本地${matchedLocal.channel.label}补全');
    }

    // 6. 自动推断关联的身份码类型
    final inferredId = inferIdentityCodeType(
      stationName: stationName,
      description: latestDescription,
      rawText: [
        rawTimelineJson ?? '',
        matchedLocal?.snippet ?? '',
      ].join(' '),
    );

    return WaybillQueryResult(
      courier: courier,
      status: status,
      pickupCode: pickupCode,
      stationName: stationName,
      location: location.isNotEmpty ? location : stationName,
      latestDescription: latestDescription.isNotEmpty
          ? latestDescription
          : _emptyResultHint(courier, pickupCode),
      rawTimelineJson: rawTimelineJson,
      sourceHint: sources.isEmpty
          ? _emptySourceHint(courier)
          : sources.join(' + '),
      inferredIdentityCode: inferredId,
    );
  }

  static String _emptyResultHint(CourierType courier, String pickupCode) {
    if (pickupCode.isNotEmpty) return '已获取取件码 $pickupCode';
    if (courier == CourierType.jd) {
      return '京东自营单号需校验收件人手机尾号，请点下方「京东官查」直接查看';
    }
    if (courier == CourierType.sf) {
      return '顺丰加密单号需校验收件人手机尾号，请点下方「顺丰官查」查看完整轨迹';
    }
    return '暂未查到公开轨迹（可能尚未揽收或需验证尾号），可点下方「网页查件」或切换快递公司重查';
  }

  static String _emptySourceHint(CourierType courier) {
    if (courier == CourierType.jd) return '京东需官查';
    if (courier == CourierType.sf) return '顺丰需官查';
    return '暂未查到轨迹';
  }

  /// 构建有序去重的候选承运商编码列表
  static List<String> _buildCandidateComCodes({
    required List<String> autoCandidates,
    required CourierType primaryCourier,
    required bool lockedByUser,
  }) {
    final result = <String>[];
    void addIfValid(String? code) {
      if (code == null) return;
      final norm = code.trim().toLowerCase();
      if (norm.isEmpty || result.contains(norm)) return;
      result.add(norm);
    }

    final primaryCode = courierToComCode(primaryCourier);
    if (lockedByUser) {
      addIfValid(primaryCode);
      for (final c in autoCandidates) {
        addIfValid(c);
      }
    } else {
      for (final c in autoCandidates) {
        addIfValid(c);
      }
      addIfValid(primaryCode);
    }
    return result;
  }

  /// 按运单号、尾号后四位或承运商+驿站名在本地短信/通知库中寻找最匹配的取件码
  static ParsedPickupRecord? matchLocalRecordForTracking({
    required String trackingNumber,
    required CourierType courier,
    String stationName = '',
    required List<ParsedPickupRecord> localRecords,
  }) {
    final tn = trackingNumber.trim().toUpperCase();
    final tail4 = tn.length >= 4 ? tn.substring(tn.length - 4) : '';
    final normStation = stationName.trim();

    // 1) 完整运单号精确命中
    for (final r in localRecords) {
      if (r.trackingNumber.isNotEmpty &&
          r.trackingNumber.trim().toUpperCase() == tn) {
        return r;
      }
    }
    // 2) 运单号后四位命中（若有承运商信息，要求不冲突）
    if (tail4.isNotEmpty) {
      for (final r in localRecords) {
        if (r.trackingTail.trim().toUpperCase() == tail4) {
          final carrierCompatible = courier == CourierType.other ||
              r.courier == CourierType.other ||
              r.courier == courier;
          if (carrierCompatible) return r;
        }
      }
    }
    // 3) 明确驿站名 + 同承运商兜底（仅当驿站名具体且唯一命中时）
    if (normStation.length >= 3 && courier != CourierType.other) {
      final hits = localRecords
          .where(
            (r) =>
                r.courier == courier &&
                r.stationName.isNotEmpty &&
                (r.stationName.contains(normStation) ||
                    normStation.contains(r.stationName)),
          )
          .toList();
      if (hits.length == 1) return hits.single;
    }
    return null;
  }

  /// 将查询结果合并回已有的 ManualTrackingItem（保留用户自定义备注、手工承运商与手工身份码覆盖）
  static ManualTrackingItem applyQueryResult(
    ManualTrackingItem current,
    WaybillQueryResult result,
  ) {
    final nextCode =
        result.pickupCode.isNotEmpty ? result.pickupCode : current.pickupCode;
    final nextStation = result.stationName.isNotEmpty
        ? result.stationName
        : current.stationName;
    final nextStatus = current.pickedUpAt != null
        ? PackageStatus.pickedUp
        : (nextCode.isNotEmpty && !result.status.isCompleted
            ? PackageStatus.arrived
            : result.status);
    final nextIdentity = current.identityCodeManuallySet
        ? current.boundIdentityCode
        : (result.inferredIdentityCode ?? current.boundIdentityCode);
    final nextCourier = current.courierManuallySet
        ? current.courier
        : (result.courier != CourierType.other
            ? result.courier
            : current.courier);

    return current.copyWith(
      courier: nextCourier,
      pickupCode: nextCode,
      stationName: nextStation,
      location: result.location.isNotEmpty ? result.location : current.location,
      status: nextStatus,
      latestDescription: result.latestDescription.isNotEmpty
          ? result.latestDescription
          : current.latestDescription,
      rawTimelineJson: result.rawTimelineJson ?? current.rawTimelineJson,
      boundIdentityCode: nextIdentity,
      sourceHint: result.sourceHint,
      lastUpdatedAt: DateTime.now(),
    );
  }

  /// 调用快递100权威单号前缀识别接口获取候选承运商编码列表
  Future<List<String>> _detectCarrierCandidates(
    http.Client client,
    String mailNo,
  ) async {
    try {
      final resp = await client
          .get(
            Uri.parse(
              'https://www.kuaidi100.com/autonumber/autoComNum?text=${Uri.encodeComponent(mailNo)}',
            ),
            headers: const {
              'User-Agent': _ua,
              'Referer': 'https://www.kuaidi100.com/',
            },
          )
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map || decoded['auto'] is! List) return const [];
      final out = <String>[];
      for (final item in decoded['auto'] as List) {
        if (item is! Map) continue;
        final code = (item['comCode'] ?? '').toString().trim().toLowerCase();
        if (code.isNotEmpty && !out.contains(code)) {
          out.add(code);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// 菜鸟官方无线按单号查询（统一输出标准 `{tag, time, text}` 节点）
  Future<WaybillQueryResult?> _queryCainiaoDetail(
    http.Client client,
    String cookies,
    String mailNo, {
    String? cpCodeHint,
  }) async {
    final attempts = <Map<String, dynamic>>[
      {'mailNo': mailNo},
      if (cpCodeHint != null && cpCodeHint.isNotEmpty)
        {'mailNo': mailNo, 'cpCode': cpCodeHint},
    ];

    for (final payload in attempts) {
      final rawJson = await _mtopCall(
        client,
        cookies,
        api:
            'mtop.cnwireless.cnlogisticdetailservice.wapquerylogisticpackagebymailno',
        v: '1.0',
        dataRaw: jsonEncode(payload),
      );
      if (rawJson == null || rawJson.isEmpty) continue;
      final parsed = parseCainiaoDetailPayload(rawJson);
      if (parsed != null) return parsed;
    }
    return null;
  }

  /// 解析菜鸟单号详情 JSONP/JSON（纯逻辑方法，便于单测）
  static WaybillQueryResult? parseCainiaoDetailPayload(String rawJson) {
    try {
      final s = TaobaoH5Connector.stripJsonp(rawJson);
      final root = jsonDecode(s);
      if (root is! Map<String, dynamic>) return null;
      final data = root['data'];
      if (data is! Map<String, dynamic> || data.isEmpty) return null;

      var code = '';
      var station = '';
      var cp = '';
      final timeline = <Map<String, String>>[];

      const codeKeys = [
        'takeCode',
        'fetchCode',
        'pickupCode',
        'shelfCode',
        'pickCode',
        'pickupNo',
        'takeNo',
        'fetchNo',
        'ticketCode',
        'codeValue',
        'pickupCodeText',
        'verifyCode',
        'pickCodeText',
      ];
      const stationKeys = [
        'stationName',
        'siteName',
        'stationDesc',
        'pickupPointName',
        'siteAddrName',
      ];
      const cpKeys = [
        'cpName',
        'expressCompanyName',
        'companyName',
        'cpCode',
      ];

      bool isPlausible(String v) {
        if (v.isEmpty || v.length > 14 || _phoneReg.hasMatch(v)) return false;
        if (RegExp(r'^\d{10,}$').hasMatch(v)) return false;
        return _shelfCodeReg.hasMatch(v) || _shortCodeReg.hasMatch(v);
      }

      void walk(dynamic node) {
        if (node is Map) {
          final m = node.cast<String, dynamic>();
          for (final k in codeKeys) {
            final v = m[k]?.toString().trim() ?? '';
            if (isPlausible(v)) {
              if (code.isEmpty ||
                  (_shelfCodeReg.hasMatch(v) && !_shelfCodeReg.hasMatch(code))) {
                code = v;
              }
            }
          }
          for (final k in stationKeys) {
            final st = m[k]?.toString().trim() ?? '';
            if (st.isNotEmpty && station.isEmpty) station = st;
          }
          for (final k in cpKeys) {
            final c = m[k]?.toString().trim() ?? '';
            if (c.isNotEmpty && cp.isEmpty) cp = c;
          }
          // 提取轨迹节点：兼容菜鸟不同接口版本的字段名，统一输出 {tag, time, text}
          final desc = (m['standerdDesc'] ??
                  m['statusDesc'] ??
                  m['actionDesc'] ??
                  m['desc'] ??
                  m['content'] ??
                  m['context'] ??
                  '')
              .toString()
              .trim();
          final rawTime = m['time'] ??
              m['statusTime'] ??
              m['ftime'] ??
              m['acceptTime'] ??
              m['operateTime'] ??
              m['actionTime'] ??
              m['timeStr'];
          final normTime = normalizeTraceTime(rawTime);
          if (desc.length >= 4 && normTime != null) {
            final tag = (m['statusName'] ??
                    m['status'] ??
                    m['action'] ??
                    m['opName'] ??
                    '')
                .toString()
                .trim();
            timeline.add({
              'tag': _isReadableTag(tag) ? tag : '',
              'time': normTime,
              'text': desc,
            });
            if (code.isEmpty) {
              final tm = _pickupCodeTextReg.firstMatch(desc);
              if (tm != null && isPlausible(tm.group(1)!)) {
                code = tm.group(1)!;
              }
            }
            if (station.isEmpty) {
              final extracted = extractPickupPointName(desc);
              if (extracted.isNotEmpty) station = extracted;
            }
          }
          for (final v in m.values) {
            walk(v);
          }
        } else if (node is List) {
          for (final item in node) {
            walk(item);
          }
        }
      }

      walk(data);

      if (code.isEmpty && timeline.isEmpty && station.isEmpty) return null;

      // 去重并按时间倒序排列（最新在前）
      final seen = <String>{};
      final dedupTimeline = <Map<String, String>>[];
      for (final n in timeline) {
        final k = '${n['time']}|${n['text']}';
        if (seen.add(k)) dedupTimeline.add(n);
      }
      dedupTimeline.sort((a, b) => (b['time'] ?? '').compareTo(a['time'] ?? ''));

      var derivedStatus =
          code.isNotEmpty ? PackageStatus.arrived : PackageStatus.transit;
      if (dedupTimeline.isNotEmpty) {
        derivedStatus = LogisticsStatusEngine.derive(
          events: dedupTimeline,
          pickupCode: code,
        ).status;
      }
      final latestDesc =
          dedupTimeline.isNotEmpty ? (dedupTimeline.first['text'] ?? '') : '';

      return WaybillQueryResult(
        courier: courierFromComCode(cp),
        status: derivedStatus,
        pickupCode: code,
        stationName: station,
        latestDescription: latestDesc,
        rawTimelineJson:
            dedupTimeline.isNotEmpty ? jsonEncode(dedupTimeline) : null,
        sourceHint: '菜鸟接口',
      );
    } catch (_) {
      return null;
    }
  }

  static bool _isReadableTag(String tag) {
    if (tag.isEmpty || tag.length > 16) return false;
    // 过滤纯英文状态码（如 TRANSPORT / SIGN）或纯数字
    return RegExp(r'[\u4e00-\u9fa5]').hasMatch(tag);
  }

  Future<({String pickupCode, String stationName, CourierType courier})?>
      _matchCainiaoStationList(
    http.Client client,
    String cookies,
    String mailNo,
  ) async {
    final traceId =
        '${DateTime.now().millisecondsSinceEpoch}-q${DateTime.now().microsecond % 10000}';
    final rawJson = await _mtopCall(
      client,
      cookies,
      api: 'mtop.cainiao.pickup.plus.queryMultiStaPackages4Xy',
      v: '1.0',
      dataRaw: jsonEncode({
        'stationType': 'XY',
        'source': '',
        'traceId': traceId,
        'pageNo': 1,
        'pageSize': 30,
      }),
    );
    if (rawJson == null || rawJson.isEmpty) return null;
    final root = jsonDecode(TaobaoH5Connector.stripJsonp(rawJson));
    if (root is! Map<String, dynamic>) return null;

    const codeKeys = [
      'takeCode',
      'fetchCode',
      'pickupCode',
      'shelfCode',
      'pickCode',
      'pickupNo',
      'takeNo',
      'fetchNo',
      'codeValue',
      'pickupCodeText',
    ];
    const mailKeys = [
      'mailNo',
      'waybillNo',
      'trackingNo',
      'trackingNumber',
      'mailno',
    ];

    ({String pickupCode, String stationName, CourierType courier})? hit;

    void walk(dynamic node) {
      if (hit != null) return;
      if (node is Map) {
        final m = node.cast<String, dynamic>();
        var mail = '';
        for (final k in mailKeys) {
          final v = m[k]?.toString().trim().toUpperCase() ?? '';
          if (v.length >= 8) {
            mail = v;
            break;
          }
        }
        if (mail == mailNo) {
          var code = '';
          for (final k in codeKeys) {
            final v = m[k]?.toString().trim() ?? '';
            if (v.isNotEmpty && (_shelfCodeReg.hasMatch(v) || v.length <= 12)) {
              code = v;
              break;
            }
          }
          if (code.isNotEmpty) {
            final st =
                (m['stationName'] ?? m['siteName'] ?? '').toString().trim();
            final cp = (m['cpName'] ?? m['expressCompanyName'] ?? '')
                .toString()
                .trim();
            hit = (
              pickupCode: code,
              stationName: st.isNotEmpty ? st : '菜鸟驿站',
              courier: courierFromComCode(cp),
            );
            return;
          }
        }
        for (final v in m.values) {
          walk(v);
        }
      } else if (node is List) {
        for (final item in node) {
          walk(item);
        }
      }
    }

    walk(root);
    return hit;
  }

  /// 获取/刷新百度快递查询所需的 `tokenV2` 与会话 Cookie
  Future<_BaiduSession?> _getBaiduSession(
    http.Client client, {
    bool forceRefresh = false,
  }) async {
    final cached = _baiduSessionCache;
    if (!forceRefresh && cached != null && cached.isFresh) {
      return cached;
    }
    try {
      final resp = await client
          .get(
            Uri.parse(
              'https://www.baidu.com/s?wd=%E5%BF%AB%E9%80%92%E6%9F%A5%E8%AF%A2',
            ),
            headers: const {'User-Agent': _ua},
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return null;
      final tokenMatch = _baiduTokenReg.firstMatch(resp.body);
      final tokenV2 = tokenMatch?.group(1);
      if (tokenV2 == null || tokenV2.isEmpty) return null;

      final setCookie = resp.headers['set-cookie'] ?? '';
      final cookies = <String, String>{};
      for (final m in _setCookiePairReg.allMatches(setCookie)) {
        final k = m.group(1)!.trim();
        final v = m.group(2)!.trim();
        final lower = k.toLowerCase();
        if (lower == 'path' ||
            lower == 'domain' ||
            lower == 'expires' ||
            lower == 'max-age' ||
            lower == 'samesite' ||
            lower == 'secure' ||
            lower == 'httponly') {
          continue;
        }
        cookies[k] = v;
      }
      final cookieHeader =
          cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      final session = _BaiduSession(
        tokenV2: tokenV2,
        cookieHeader: cookieHeader,
        fetchedAt: DateTime.now(),
      );
      _baiduSessionCache = session;
      return session;
    } catch (_) {
      return null;
    }
  }

  /// 公开实时轨迹查询（百度快递 API，依次尝试候选承运商，支持令牌过期自动重刷）
  Future<WaybillQueryResult?> _queryBaiduExpress(
    http.Client client,
    String mailNo, {
    required List<String> candidateComCodes,
  }) async {
    // 顺丰/京东要求手机尾号校验，百度明确不支持，直接跳过避免无效等待
    final queryable = candidateComCodes
        .where((c) => c != 'shunfeng' && c != 'jd')
        .take(3)
        .toList();
    if (queryable.isEmpty) return null;

    var session = await _getBaiduSession(client);
    if (session == null) return null;

    for (final comCode in queryable) {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final uri = Uri.parse(
            'https://express.baidu.com/express/api/express'
            '?query_from_srcid=4115'
            '&tokenV2=${session!.tokenV2}'
            '&nu=${Uri.encodeComponent(mailNo)}'
            '&com=${Uri.encodeComponent(comCode)}',
          );
          final resp = await client
              .get(
                uri,
                headers: {
                  'User-Agent': _ua,
                  'Referer': 'https://www.baidu.com/',
                  if (session.cookieHeader.isNotEmpty)
                    'Cookie': session.cookieHeader,
                },
              )
              .timeout(const Duration(seconds: 8));
          if (resp.statusCode != 200) break;

          final decoded = jsonDecode(resp.body);
          if (decoded is! Map<String, dynamic>) break;

          // error_code == 13 表示 tokenV2 过期，强制刷新一次重试
          if (decoded['error_code']?.toString() == '13' && attempt == 0) {
            session = await _getBaiduSession(client, forceRefresh: true);
            if (session == null) return null;
            continue;
          }

          final parsed = parseBaiduExpressPayload(
            decoded,
            fallbackComCode: comCode,
          );
          if (parsed != null) return parsed;
          break;
        } catch (_) {
          break;
        }
      }
    }
    return null;
  }

  /// 解析百度快递 API 响应（纯逻辑方法，输出标准 `{tag, time, text}` 节点）
  static WaybillQueryResult? parseBaiduExpressPayload(
    Map<String, dynamic> body, {
    String fallbackComCode = '',
  }) {
    if (body['status']?.toString() != '0') return null;
    final data = body['data'];
    if (data is! Map) return null;
    final info = data['info'];
    if (info is! Map) return null;
    final rawContext = info['context'];
    if (rawContext is! List || rawContext.isEmpty) return null;

    final nodes = <Map<String, String>>[];
    var extractedCode = '';
    var extractedStation = '';

    for (final raw in rawContext) {
      if (raw is! Map) continue;
      final desc = (raw['desc'] ?? raw['context'] ?? '').toString().trim();
      if (desc.isEmpty || desc == '查无结果' || desc == '暂无数据') continue;
      final normTime = normalizeTraceTime(raw['time'] ?? raw['ftime']) ?? '';
      nodes.add({
        'tag': '',
        'time': normTime,
        'text': desc,
      });
      if (extractedCode.isEmpty) {
        final parsed = LocalPickupParser.parse(desc);
        if (parsed != null) {
          extractedCode = parsed.pickupCode;
          if (extractedStation.isEmpty) extractedStation = parsed.stationName;
        }
      }
      if (extractedStation.isEmpty) {
        final st = extractPickupPointName(desc);
        if (st.isNotEmpty) extractedStation = st;
      }
    }
    if (nodes.isEmpty) return null;

    // 按标准时间倒序排列（最新在前）
    nodes.sort((a, b) => (b['time'] ?? '').compareTo(a['time'] ?? ''));

    final comStr = (data['com'] ?? fallbackComCode).toString();
    final company = data['company'];
    final fullname = company is Map
        ? (company['fullname'] ?? company['shortname'] ?? '').toString()
        : '';
    var resolvedCourier = courierFromComCode(comStr);
    if (resolvedCourier == CourierType.other && fullname.isNotEmpty) {
      resolvedCourier = courierFromName(fullname);
    }

    // 百度 info.state == "3" 通常表示已签收
    final isBaiduSigned = info['state']?.toString() == '3';
    final derived = LogisticsStatusEngine.derive(
      events: nodes,
      isOrderSigned: isBaiduSigned,
      pickupCode: extractedCode,
    );

    return WaybillQueryResult(
      courier: resolvedCourier,
      status: derived.status,
      pickupCode: extractedCode,
      stationName: extractedStation,
      latestDescription: nodes.first['text'] ?? '',
      rawTimelineJson: jsonEncode(nodes),
      sourceHint: '实时轨迹',
    );
  }

  Future<String?> _mtopCall(
    http.Client client,
    String cookies, {
    required String api,
    required String v,
    required String dataRaw,
  }) async {
    var cookieStr = cookies;
    for (var attempt = 0; attempt < 3; attempt++) {
      final tokenMatch = _mtopTkExtractReg.firstMatch(cookieStr);
      final token = tokenMatch?.group(1)?.split('_').first ?? '';
      final t = DateTime.now().millisecondsSinceEpoch.toString();
      final sign =
          md5.convert(utf8.encode('$token&$t&$_appKey&$dataRaw')).toString();
      final url =
          'https://h5api.m.taobao.com/h5/$api/$v/?jsv=2.3.18&appKey=$_appKey&t=$t&sign=$sign&type=jsonp&dataType=jsonp&data=${Uri.encodeComponent(dataRaw)}';

      final resp = await client
          .get(
            Uri.parse(url),
            headers: {
              'User-Agent': _ua,
              'Origin': 'https://h5.m.taobao.com',
              'Referer': 'https://h5.m.taobao.com/',
              'Cookie': cookieStr,
            },
          )
          .timeout(const Duration(seconds: 10));

      final setCookies = resp.headers['set-cookie'] ?? '';
      final newTk = _mtopTkExtractReg.firstMatch(setCookies)?.group(1);
      final newTkEnc = _mtopTkEncExtractReg.firstMatch(setCookies)?.group(1);
      if (newTk != null || newTkEnc != null) {
        var updated = cookieStr;
        if (newTk != null) {
          updated = updated.contains(_mtopTkHasReg)
              ? updated.replaceAllMapped(
                  _mtopTkReplaceReg,
                  (m) => '${m[1]}_m_h5_tk=$newTk',
                )
              : '$updated; _m_h5_tk=$newTk';
        }
        if (newTkEnc != null) {
          updated = updated.contains('_m_h5_tk_enc=')
              ? updated.replaceAllMapped(
                  _mtopTkEncReplaceReg,
                  (m) => '${m[1]}_m_h5_tk_enc=$newTkEnc',
                )
              : '$updated; _m_h5_tk_enc=$newTkEnc';
        }
        cookieStr = updated;
        await _authStore.updateCookieTokenFields(
          'taobao',
          token: newTk,
          tokenEnc: newTkEnc,
        );
      }

      final body = resp.body;
      final isTokenErr = body.contains('FAIL_SYS_TOKEN_EMPTY') ||
          body.contains('FAIL_SYS_TOKEN_EXPIRED');
      if (isTokenErr && attempt < 2) {
        await Future.delayed(const Duration(milliseconds: 150));
        continue;
      }
      return body;
    }
    return null;
  }
}
