import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../models/trip_models.dart';

class LiveRouteStopNode {
  final int seq;
  final int stationId;
  final int routeType;
  final String stationName;
  final String arsId;
  final String direction;
  final bool isVirtual;
  final double lat;
  final double lng;

  const LiveRouteStopNode({
    required this.seq,
    this.stationId = 0,
    this.routeType = 1,
    required this.stationName,
    required this.arsId,
    required this.direction,
    this.isVirtual = false,
    required this.lat,
    required this.lng,
  });
}

class LiveRunningBus {
  final String plateNo;
  final int sectOrd;
  final String currentStopName;
  final String direction;
  final bool isAtStop;
  final String seatInfo;
  final int? stopsAwayFromMyStop;

  const LiveRunningBus({
    required this.plateNo,
    required this.sectOrd,
    required this.currentStopName,
    this.direction = '',
    required this.isAtStop,
    this.seatInfo = '',
    this.stopsAwayFromMyStop,
  });
}

/// bus.go.kr 정거장별 공식 실시간 도착 예정 정보 (1번째 · 2번째 버스)
class OfficialStopArrivalEta {
  final String stopName;
  final String arsId;
  final String firstBusEta;
  final String firstBusPlate;
  final String secondBusEta;
  final String secondBusPlate;
  final String stopFirstTime;
  final String stopLastTime;
  final bool isServiceEnded;

  const OfficialStopArrivalEta({
    required this.stopName,
    required this.arsId,
    required this.firstBusEta,
    this.firstBusPlate = '',
    required this.secondBusEta,
    this.secondBusPlate = '',
    this.stopFirstTime = '',
    this.stopLastTime = '',
    this.isServiceEnded = false,
  });
}

class RealtimeBusSnapshot {
  final String busNo;
  final int? routeId;
  final DateTime fetchedAt;
  final List<LiveRouteStopNode> allOrderedStops;
  final List<LiveRouteStopNode> airportBoundStops;
  final LiveRouteStopNode? matchedUserStop;
  final OfficialStopArrivalEta? officialEta;
  final List<LiveRunningBus> approachingBuses;
  final List<LiveRunningBus> allRunningBuses;
  final String? noticeMessage;
  final bool throttledFromCache;

  const RealtimeBusSnapshot({
    required this.busNo,
    this.routeId,
    required this.fetchedAt,
    this.allOrderedStops = const [],
    this.airportBoundStops = const [],
    this.matchedUserStop,
    this.officialEta,
    this.approachingBuses = const [],
    this.allRunningBuses = const [],
    this.noticeMessage,
    this.throttledFromCache = false,
  });

  String get fetchedAtHm => DateFormat('HH:mm:ss').format(fetchedAt);
}

/// 서울대중교통(bus.go.kr/app) 및 운수사 실시간 위치 시스템과 직접 연동하여
/// 1) 선택한 출발 정거장의 실시간 도착 예정 시간(분·남은 정거장)과
/// 2) 전체 노선 정거장별 현재 운행 중인 버스 위치를 조회합니다. (페이지 진입 및 새로고침 시에만 호출)
class RealtimeBusLocationService {
  static final RealtimeBusLocationService instance =
      RealtimeBusLocationService._();
  RealtimeBusLocationService._();

  final Map<String, int> _routeIdCache = {};
  final Map<String, RealtimeBusSnapshot> _snapshotCache = {};
  http.Client _httpClient = http.Client();

  static const Duration _autoEntryCacheTtl = Duration(seconds: 40);
  static const Duration _manualRefreshCooldown = Duration(seconds: 10);

  /// 테스트용 HTTP 클라이언트 주입 및 캐시 초기화
  void debugSetHttpClient(http.Client client) {
    _httpClient = client;
  }

  void clearCache() {
    _routeIdCache.clear();
    _snapshotCache.clear();
  }

  /// 추가 네트워크 호출 없이 메모리 캐시에 저장된 최신 스냅샷 조회
  RealtimeBusSnapshot? peekCachedSnapshot(String rawBusNo) {
    final cleanNo = _extractSearchBusNo(rawBusNo);
    return _snapshotCache[cleanNo.toUpperCase()];
  }

  /// 서로 다른 데이터 소스(bus.go.kr 정거장명 vs 운수사 시간표 정거장명) 간 정거장 일치 여부 판별
  static bool isSameOrFuzzyStop(String a, String b) {
    final ta = a.trim().toLowerCase();
    final tb = b.trim().toLowerCase();
    if (ta.isEmpty || tb.isEmpty) return false;
    if (ta == tb) return true;

    final ca = _cleanStopToken(ta);
    final cb = _cleanStopToken(tb);
    if (ca.isEmpty || cb.isEmpty) return false;
    if (ca == cb) return true;
    if (ca.length >= 2 && cb.contains(ca)) return true;
    if (cb.length >= 2 && ca.contains(cb)) return true;
    return false;
  }

  static String _cleanStopToken(String s) => s
      .replaceAll(RegExp(r'\(.*?\)'), '')
      .replaceAll(RegExp(r'(역|동|구|주민센터|정류장|중앙차로|공항버스|\s+|[.·/-])'), '')
      .trim()
      .toLowerCase();

  static const Map<String, String> _topisHeaders = {
    'Referer': 'https://bus.go.kr/app/',
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0.0.0 Mobile Safari/537.36',
  };

  Future<RealtimeBusSnapshot> fetchLiveStatus({
    required TransportStop stop,
    String homeLocationQuery = '',
    String? preferredStopName,
    bool forceManualRefresh = false,
    bool stopChangedImmediate = false,
  }) async {
    final cleanNo = _extractSearchBusNo(stop.busNo);
    final cacheKey = cleanNo.toUpperCase();
    final cached = _snapshotCache[cacheKey];
    final now = DateTime.now();

    // 출발 정거장만 바꾼 경우: 전체 버스 위치 캐시는 재활용하되 해당 정거장의 공식 도착예정(ETA)만 즉시 조회
    if (stopChangedImmediate &&
        cached != null &&
        cached.routeId != null &&
        cached.airportBoundStops.isNotEmpty) {
      final updated = await _refreshEtaOnlyForStop(
        cached,
        cleanNo: cleanNo,
        homeLocationQuery: homeLocationQuery,
        preferredStopName: preferredStopName,
      );
      _snapshotCache[cacheKey] = updated;
      return updated;
    }

    if (cached != null) {
      final elapsed = now.difference(cached.fetchedAt);
      if (forceManualRefresh && elapsed < _manualRefreshCooldown) {
        return RealtimeBusSnapshot(
          busNo: cached.busNo,
          routeId: cached.routeId,
          fetchedAt: cached.fetchedAt,
          allOrderedStops: cached.allOrderedStops,
          airportBoundStops: cached.airportBoundStops,
          matchedUserStop: cached.matchedUserStop,
          officialEta: cached.officialEta,
          approachingBuses: cached.approachingBuses,
          allRunningBuses: cached.allRunningBuses,
          noticeMessage: cached.noticeMessage,
          throttledFromCache: true,
        );
      }
      if (!forceManualRefresh && elapsed < _autoEntryCacheTtl) {
        if (preferredStopName != null &&
            preferredStopName.trim().isNotEmpty &&
            (cached.matchedUserStop == null ||
                !isSameOrFuzzyStop(
                  cached.matchedUserStop!.stationName,
                  preferredStopName,
                )) &&
            cached.routeId != null) {
          final updated = await _refreshEtaOnlyForStop(
            cached,
            cleanNo: cleanNo,
            homeLocationQuery: homeLocationQuery,
            preferredStopName: preferredStopName,
          );
          _snapshotCache[cacheKey] = updated;
          return updated;
        }
        return cached;
      }
    }

    // 번호가 없는 지방 시외·고속 공항버스는 불필요한 서울 버스 API 호출 없이 즉시 안내 반환
    if (!RegExp(r'\d').hasMatch(cleanNo)) {
      final intercityFallback = RealtimeBusSnapshot(
        busNo: stop.busNo,
        fetchedAt: now,
        noticeMessage:
            '시외·고속 공항버스는 시내 정류장 실시간 위치 제공 대상이 아니에요. 아래 공식 운행·시간표 안내에서 배차 시간을 확인해 주세요.',
      );
      _snapshotCache[cacheKey] = intercityFallback;
      return intercityFallback;
    }

    // 1순위: 서울대중교통(bus.go.kr/app) 실시간 버스 위치 + 정거장 도착 예정(분·정거장) 조회
    final topisResult = await _fetchFromTopisWeb(
      cleanNo: cleanNo,
      homeLocationQuery: homeLocationQuery,
      preferredStopName: preferredStopName,
    );
    if (topisResult != null) {
      _snapshotCache[cacheKey] = topisResult;
      return topisResult;
    }

    // 2순위: K리무진 공식 실시간 위치 페이지 조회
    if (cleanNo.startsWith('670') || cleanNo.startsWith('N670')) {
      final klimoResult = await _fetchFromKlimousineHtml(
        cleanNo: cleanNo,
        homeLocationQuery: homeLocationQuery,
        preferredStopName: preferredStopName,
      );
      if (klimoResult != null) {
        _snapshotCache[cacheKey] = klimoResult;
        return klimoResult;
      }
    }

    final fallback = RealtimeBusSnapshot(
      busNo: stop.busNo,
      fetchedAt: now,
      noticeMessage:
          '이 노선은 서울대중교통 실시간 위치 제공 대상 외 지역 노선이에요. 아래 운수사 공식 안내에서 운행 현황을 확인해 주세요.',
    );
    _snapshotCache[cacheKey] = fallback;
    return fallback;
  }

  String _extractSearchBusNo(String rawBusNo) {
    final m = RegExp(r'^([A-Za-z]?\d+(?:-\d+)?[A-Za-z]?)').firstMatch(rawBusNo);
    final code = (m != null ? m.group(1)! : rawBusNo).toUpperCase();
    return code.replaceFirst(RegExp(r'^A(?=\d{4})'), '');
  }

  Future<RealtimeBusSnapshot?> _fetchFromTopisWeb({
    required String cleanNo,
    required String homeLocationQuery,
    required String? preferredStopName,
  }) async {
    try {
      int? routeId = _routeIdCache[cleanNo];
      if (routeId == null) {
        final searchUri = Uri.parse(
          'https://bus.go.kr/sbus/bus/selectVApiTotalstr.do?pageIndex=1&recordCountPerPage=30&strkey=${Uri.encodeQueryComponent(cleanNo)}',
        );
        final searchRes = await _httpClient
            .get(searchUri, headers: _topisHeaders)
            .timeout(const Duration(seconds: 6));
        if (searchRes.statusCode != 200) return null;

        final searchJson =
            jsonDecode(utf8.decode(searchRes.bodyBytes)) as Map<String, dynamic>;
        final list =
            (searchJson['ResponseVO']?['data']?['resultList'] as List<dynamic>?) ??
                [];

        Map<String, dynamic>? bestHit;
        for (final raw in list) {
          final item = raw as Map<String, dynamic>;
          if (item['strdiv'] != 1) continue;
          final nm = (item['strnm'] ?? '').toString().toUpperCase();
          final no = (item['strno'] ?? '').toString().toUpperCase();
          final keyDesc = (item['strkey'] ?? '').toString();
          final aPrefixed = 'A$cleanNo';
          final matchesCode =
              nm == cleanNo ||
              no == cleanNo ||
              nm == aPrefixed ||
              no == aPrefixed ||
              (cleanNo.startsWith('6705') && nm.startsWith('6705')) ||
              (nm.startsWith(cleanNo) && keyDesc.contains('공항'));
          if (!matchesCode) continue;

          if (keyDesc.contains('공항')) {
            bestHit = item;
            break;
          }
          bestHit ??= item;
        }
        if (bestHit == null) return null;
        routeId = (bestHit['strid'] as num?)?.toInt();
        if (routeId == null) return null;
        _routeIdCache[cleanNo] = routeId;
      }

      final posUri = Uri.parse(
        'https://bus.go.kr/sbus/bus/selectBusposInfo.do?routeId=$routeId&isLowBus=false',
      );
      final posRes = await _httpClient
          .get(posUri, headers: _topisHeaders)
          .timeout(const Duration(seconds: 6));
      if (posRes.statusCode != 200) return null;

      final posJson =
          jsonDecode(utf8.decode(posRes.bodyBytes)) as Map<String, dynamic>;
      final data = posJson['ResponseVO']?['data'] as Map<String, dynamic>?;
      if (data == null) return null;

      final rawStops = (data['resultRouteStop'] as List<dynamic>?) ?? [];
      final rawBuses = (data['resultRouteBuspos'] as List<dynamic>?) ?? [];
      if (rawStops.isEmpty) return null;

      final allStops = <LiveRouteStopNode>[];
      final stopBySeq = <int, LiveRouteStopNode>{};

      for (final rs in rawStops) {
        final m = rs as Map<String, dynamic>;
        final seq = (m['seq'] as num?)?.toInt() ?? 0;
        if (seq <= 0) continue;
        final stName = (m['stationName'] ?? '').toString().trim();
        final node = LiveRouteStopNode(
          seq: seq,
          stationId: (m['station'] as num?)?.toInt() ?? 0,
          routeType: (m['routeType'] as num?)?.toInt() ?? 1,
          stationName: stName,
          arsId: (m['arsId'] ?? '').toString().trim(),
          direction: (m['direction'] ?? '').toString().trim(),
          isVirtual: stName.contains('(가상)'),
          lat: (m['gpsY'] as num?)?.toDouble() ?? 37.55,
          lng: (m['gpsX'] as num?)?.toDouble() ?? 126.97,
        );
        allStops.add(node);
        stopBySeq[seq] = node;
      }

      // 공항행(인천공항 방면) 실제 승차 정거장 추출
      var airportBound = allStops
          .where(
            (s) =>
                !s.isVirtual &&
                (s.direction.contains('공항') ||
                    s.direction.contains('T1') ||
                    s.direction.contains('T2')),
          )
          .toList();
      if (airportBound.isEmpty) {
        airportBound = allStops.where((s) => !s.isVirtual).toList();
      }

      final myStop = _matchUserBoardingStop(
        airportBound,
        homeLocationQuery: homeLocationQuery,
        preferredStopName: preferredStopName,
      );

      // 선택한 출발 정거장의 bus.go.kr 공식 실시간 도착 예정 시간(분 / 몇 번째 전) 조회
      OfficialStopArrivalEta? officialEta;
      if (myStop != null) {
        officialEta = await _fetchOfficialStopArrivalEta(
          routeId: routeId,
          cleanNo: cleanNo,
          stopNode: myStop,
        );
      }

      final minAirportSeq =
          airportBound.isNotEmpty ? airportBound.first.seq : 1;

      final allRunning = <LiveRunningBus>[];
      final approaching = <LiveRunningBus>[];

      for (final rb in rawBuses) {
        final m = rb as Map<String, dynamic>;
        final sectOrd = (m['sectOrd'] as num?)?.toInt() ?? 0;
        final stopNode = stopBySeq[sectOrd];
        final stopName = stopNode?.stationName ?? '$sectOrd번 구간';
        final plate = (m['plainNo'] ?? m['vehNo'] ?? '운행차량').toString().trim();
        final isAtStop = (m['stopFlag'] ?? '').toString() == '1';
        final dir =
            (m['adirection'] ?? stopNode?.direction ?? '').toString().trim();
        final seatRaw = (m['rerdenum'] ?? '').toString().trim();
        final seatInfo =
            (seatRaw.isNotEmpty && seatRaw != '99석' && seatRaw != '0석')
                ? seatRaw
                : '';

        int? stopsAway;
        if (myStop != null &&
            sectOrd >= minAirportSeq &&
            sectOrd <= myStop.seq) {
          stopsAway = airportBound
              .where((s) => s.seq > sectOrd && s.seq <= myStop.seq)
              .length;
        }

        final liveBus = LiveRunningBus(
          plateNo: plate,
          sectOrd: sectOrd,
          currentStopName: stopName.replaceAll('(가상)', '').trim(),
          direction: dir,
          isAtStop: isAtStop,
          seatInfo: seatInfo,
          stopsAwayFromMyStop: stopsAway,
        );
        allRunning.add(liveBus);
        if (stopsAway != null) {
          approaching.add(liveBus);
        }
      }

      approaching.sort(
        (a, b) =>
            (a.stopsAwayFromMyStop ?? 999).compareTo(b.stopsAwayFromMyStop ?? 999),
      );

      return RealtimeBusSnapshot(
        busNo: cleanNo,
        routeId: routeId,
        fetchedAt: DateTime.now(),
        allOrderedStops: allStops.where((s) => !s.isVirtual).toList(),
        airportBoundStops: airportBound
            .where((s) => !s.stationName.contains('인천공항'))
            .toList(),
        matchedUserStop: myStop,
        officialEta: officialEta,
        approachingBuses: approaching,
        allRunningBuses: allRunning,
      );
    } catch (_) {
      return null;
    }
  }

  /// bus.go.kr/app 공식 정거장 도착 예정 정보(selectBusArrive.do) 호출
  Future<OfficialStopArrivalEta?> _fetchOfficialStopArrivalEta({
    required int routeId,
    required String cleanNo,
    required LiveRouteStopNode stopNode,
  }) async {
    try {
      final uri = Uri.parse(
        'https://bus.go.kr/sbus/bus/selectBusArrive.do'
        '?rtid=$routeId'
        '&stnuid=${Uri.encodeQueryComponent(stopNode.arsId)}'
        '&rttp=${stopNode.routeType}'
        '&stopId=${stopNode.stationId}'
        '&stopOrd=${stopNode.seq}'
        '&rtnm=${Uri.encodeQueryComponent(cleanNo)}',
      );
      final res = await _httpClient
          .get(uri, headers: _topisHeaders)
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;

      final json =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final list =
          (json['ResponseVO']?['data']?['resultList'] as List<dynamic>?) ?? [];
      if (list.isEmpty) return null;

      final item = list.first as Map<String, dynamic>;
      final stat1 = (item['stat1'] as num?)?.toInt() ?? 0;
      final statnm1 = (item['statnm1'] ?? '').toString().trim();
      final avgs1 = (item['avgs1'] ?? '').toString().trim();
      final busnum1 = (item['busnum1'] ?? '').toString().trim();

      final statnm2 = (item['statnm2'] ?? '').toString().trim();
      final avgs2 = (item['avgs2'] ?? '').toString().trim();
      final busnum2 = (item['busnum2'] ?? '').toString().trim();

      final firstTm = (item['fstallctm'] ?? '').toString().trim();
      final lastTm = (item['lstallctm'] ?? '').toString().trim();

      String formatSlot(String avgs, String statNm) {
        if (avgs.isNotEmpty) {
          return avgs
              .replaceAll('[', ' (')
              .replaceAll(']', ')')
              .replaceAll('번째 전', '정거장 전');
        }
        if (statNm.isNotEmpty) return statNm;
        return '운행 정보 확인 중';
      }

      return OfficialStopArrivalEta(
        stopName: stopNode.stationName,
        arsId: stopNode.arsId,
        firstBusEta: formatSlot(avgs1, statnm1),
        firstBusPlate: busnum1,
        secondBusEta: formatSlot(avgs2, statnm2),
        secondBusPlate: busnum2,
        stopFirstTime: firstTm == ':' ? '' : firstTm,
        stopLastTime: lastTm == ':' ? '' : lastTm,
        isServiceEnded: stat1 == -4 || statnm1.contains('운행종료'),
      );
    } catch (_) {
      return null;
    }
  }

  Future<RealtimeBusSnapshot> _refreshEtaOnlyForStop(
    RealtimeBusSnapshot cached, {
    required String cleanNo,
    required String homeLocationQuery,
    required String? preferredStopName,
  }) async {
    final myStop = _matchUserBoardingStop(
      cached.airportBoundStops,
      homeLocationQuery: homeLocationQuery,
      preferredStopName: preferredStopName,
    );

    OfficialStopArrivalEta? eta;
    if (myStop != null && cached.routeId != null) {
      eta = await _fetchOfficialStopArrivalEta(
        routeId: cached.routeId!,
        cleanNo: cleanNo,
        stopNode: myStop,
      );
    }

    final minSeq = cached.airportBoundStops.isNotEmpty
        ? cached.airportBoundStops.first.seq
        : 1;
    final approaching = <LiveRunningBus>[];
    for (final b in cached.allRunningBuses) {
      if (myStop != null && b.sectOrd >= minSeq && b.sectOrd <= myStop.seq) {
        final away = cached.airportBoundStops
            .where((s) => s.seq > b.sectOrd && s.seq <= myStop.seq)
            .length;
        approaching.add(
          LiveRunningBus(
            plateNo: b.plateNo,
            sectOrd: b.sectOrd,
            currentStopName: b.currentStopName,
            direction: b.direction,
            isAtStop: b.isAtStop,
            seatInfo: b.seatInfo,
            stopsAwayFromMyStop: away,
          ),
        );
      }
    }
    approaching.sort(
      (a, b) =>
          (a.stopsAwayFromMyStop ?? 999).compareTo(b.stopsAwayFromMyStop ?? 999),
    );

    return RealtimeBusSnapshot(
      busNo: cached.busNo,
      routeId: cached.routeId,
      fetchedAt: cached.fetchedAt,
      allOrderedStops: cached.allOrderedStops,
      airportBoundStops: cached.airportBoundStops,
      matchedUserStop: myStop,
      officialEta: eta,
      approachingBuses: approaching,
      allRunningBuses: cached.allRunningBuses,
      noticeMessage: cached.noticeMessage,
    );
  }

  Future<RealtimeBusSnapshot?> _fetchFromKlimousineHtml({
    required String cleanNo,
    required String homeLocationQuery,
    required String? preferredStopName,
  }) async {
    try {
      final target = cleanNo.startsWith('6705') ? '6705A' : cleanNo;
      final uri = Uri.parse(
        'https://www.klimousine.com/bus/realbus.php?bus_no=$target',
      );
      final res = await _httpClient
          .get(uri, headers: {'User-Agent': 'Mozilla/5.0'})
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;

      final html = utf8.decode(res.bodyBytes, allowMalformed: true);
      final items = html.split('<div class="item-box">').skip(1).toList();
      if (items.isEmpty) return null;

      final stops = <LiveRouteStopNode>[];
      final buses = <LiveRunningBus>[];
      var seq = 0;

      for (final item in items) {
        final h6 = RegExp(r'<h6>([\s\S]*?)<\/h6>').firstMatch(item);
        if (h6 == null) continue;
        final name = h6
            .group(1)!
            .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
            .replaceAll(RegExp(r'<[^>]+>'), '')
            .trim();
        if (name.isEmpty) continue;
        seq++;
        final virtual = name.contains('(가상)');
        stops.add(
          LiveRouteStopNode(
            seq: seq,
            stationName: name,
            arsId: '',
            direction: '인천공항',
            isVirtual: virtual,
            lat: 37.55,
            lng: 126.97,
          ),
        );

        final bubble = RegExp(
          r'class="bubble-box"[^>]*>([\s\S]*?)<\/div>',
        ).firstMatch(item);
        if (bubble != null) {
          final plate = bubble
              .group(1)!
              .replaceAll(RegExp(r'<[^>]+>'), '')
              .trim();
          buses.add(
            LiveRunningBus(
              plateNo: plate,
              sectOrd: seq,
              currentStopName: name.replaceAll('(가상)', '').trim(),
              direction: '인천공항',
              isAtStop: true,
            ),
          );
        }
      }

      final cityStops = stops
          .where((s) => !s.isVirtual && !s.stationName.contains('인천공항'))
          .toList();
      final myStop = _matchUserBoardingStop(
        cityStops,
        homeLocationQuery: homeLocationQuery,
        preferredStopName: preferredStopName,
      );

      final approaching = <LiveRunningBus>[];
      for (final b in buses) {
        if (myStop != null && b.sectOrd <= myStop.seq) {
          final away = cityStops
              .where((s) => s.seq > b.sectOrd && s.seq <= myStop.seq)
              .length;
          approaching.add(
            LiveRunningBus(
              plateNo: b.plateNo,
              sectOrd: b.sectOrd,
              currentStopName: b.currentStopName,
              direction: b.direction,
              isAtStop: b.isAtStop,
              stopsAwayFromMyStop: away,
            ),
          );
        }
      }
      approaching.sort(
        (a, b) =>
            (a.stopsAwayFromMyStop ?? 999).compareTo(b.stopsAwayFromMyStop ?? 999),
      );

      return RealtimeBusSnapshot(
        busNo: cleanNo,
        fetchedAt: DateTime.now(),
        allOrderedStops: stops.where((s) => !s.isVirtual).toList(),
        airportBoundStops: cityStops,
        matchedUserStop: myStop,
        approachingBuses: approaching,
        allRunningBuses: buses,
      );
    } catch (_) {
      return null;
    }
  }

  LiveRouteStopNode? _matchUserBoardingStop(
    List<LiveRouteStopNode> candidates, {
    required String homeLocationQuery,
    required String? preferredStopName,
  }) {
    final cityOnly = candidates
        .where((s) => !s.stationName.contains('인천공항'))
        .toList();
    if (cityOnly.isEmpty) return candidates.firstOrNull;

    if (preferredStopName != null && preferredStopName.trim().isNotEmpty) {
      final target = preferredStopName.trim().toLowerCase();
      final exact = cityOnly
          .where((s) => s.stationName.toLowerCase() == target)
          .firstOrNull;
      if (exact != null) return exact;

      final fuzzy = cityOnly
          .where((s) => isSameOrFuzzyStop(s.stationName, preferredStopName))
          .firstOrNull;
      if (fuzzy != null) return fuzzy;
    }

    if (homeLocationQuery.trim().isNotEmpty) {
      final tokens = homeLocationQuery
          .split(RegExp(r'[\s,·/-]+'))
          .map(_cleanStopToken)
          .where((t) => t.length >= 2)
          .toList();
      for (final tok in tokens) {
        final hit = cityOnly
            .where((s) {
              final cleanCand = _cleanStopToken(s.stationName);
              return s.stationName.toLowerCase().contains(tok) ||
                  cleanCand.contains(tok) ||
                  (cleanCand.length >= 2 && tok.contains(cleanCand));
            })
            .firstOrNull;
        if (hit != null) return hit;
      }
    }

    return cityOnly.first;
  }
}
