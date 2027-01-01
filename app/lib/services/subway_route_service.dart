import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/trip_models.dart';

class SubwayLineMeta {
  final String id;
  final String name;
  final String colorHex;
  final int waitMin;
  final String firstHm;
  final String lastHm;
  final String category;

  const SubwayLineMeta({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.waitMin,
    required this.firstHm,
    required this.lastHm,
    required this.category,
  });

  factory SubwayLineMeta.fromJson(Map<String, dynamic> json) => SubwayLineMeta(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    colorHex: (json['color'] ?? '#0090D2').toString(),
    waitMin: (json['waitMin'] as num?)?.toInt() ?? 4,
    firstHm: (json['firstHm'] ?? '05:20').toString(),
    lastHm: (json['lastHm'] ?? '23:45').toString(),
    category: (json['category'] ?? '기타').toString(),
  );
}

class SubwayStationInfo {
  final String stationName;
  final List<String> lineIds;
  final List<String> lineNames;
  final List<String> categories;

  const SubwayStationInfo({
    required this.stationName,
    required this.lineIds,
    required this.lineNames,
    required this.categories,
  });

  String get displayName =>
      stationName.endsWith('역') ? stationName : '$stationName역';

  bool get hasArexExpress => lineIds.contains('AREX_EXP');
  bool get hasArexAllStop => lineIds.contains('AREX');
}

class SubwayTimetableRecord {
  final String stationKey;
  final String stationName;
  final String lineName;
  final String direction;
  final bool isExpress;
  final int rideMinT1;
  final int rideMinT2;
  final int fareT1;
  final int fareT2;
  final String firstTrain;
  final String lastTrain;
  final List<String> weekdayTimes;
  final List<String> weekendTimes;
  final String updatedAt;

  const SubwayTimetableRecord({
    required this.stationKey,
    required this.stationName,
    required this.lineName,
    required this.direction,
    required this.isExpress,
    required this.rideMinT1,
    required this.rideMinT2,
    required this.fareT1,
    required this.fareT2,
    required this.firstTrain,
    required this.lastTrain,
    required this.weekdayTimes,
    required this.weekendTimes,
    required this.updatedAt,
  });

  String get formattedUpdatedAt {
    final t = updatedAt.trim();
    if (t.length >= 10) {
      return t.substring(0, 10).replaceAll('-', '.');
    }
    return '2027.01.01';
  }

  List<String> timesForDate(DateTime date) {
    final isWeekend =
        date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
    if (isWeekend && weekendTimes.isNotEmpty) return weekendTimes;
    return weekdayTimes.isNotEmpty ? weekdayTimes : weekendTimes;
  }

  static List<String> _parseStringList(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
      } catch (_) {}
    }
    return const [];
  }

  factory SubwayTimetableRecord.fromJson(Map<String, dynamic> json) {
    final wk = _parseStringList(json['weekdayTimes'] ?? json['weekday_times']);
    final we = _parseStringList(json['weekendTimes'] ?? json['weekend_times']);
    final rawUpdated =
        (json['updatedAt'] ?? json['updated_at'] ?? '2027-01-01').toString();
    return SubwayTimetableRecord(
      stationKey: (json['stationKey'] ?? json['station_key'] ?? '').toString(),
      stationName: SubwayRouteService.canonicalStationName(
        (json['stationName'] ?? json['station_name'] ?? '').toString(),
      ),
      lineName: (json['lineName'] ?? json['line_name'] ?? '공항철도').toString(),
      direction:
          (json['direction'] ?? '인천공항2터미널행').toString(),
      isExpress: (json['isExpress'] ?? json['is_express']) == true,
      rideMinT1:
          (json['rideMinT1'] ?? json['ride_min_t1'] as num?) is num
              ? ((json['rideMinT1'] ?? json['ride_min_t1']) as num).toInt()
              : 50,
      rideMinT2:
          (json['rideMinT2'] ?? json['ride_min_t2'] as num?) is num
              ? ((json['rideMinT2'] ?? json['ride_min_t2']) as num).toInt()
              : 57,
      fareT1:
          (json['fareT1'] ?? json['fare_t1'] as num?) is num
              ? ((json['fareT1'] ?? json['fare_t1']) as num).toInt()
              : 4450,
      fareT2:
          (json['fareT2'] ?? json['fare_t2'] as num?) is num
              ? ((json['fareT2'] ?? json['fare_t2']) as num).toInt()
              : 5050,
      firstTrain:
          (json['firstTrain'] ??
                  json['first_train'] ??
                  (wk.isNotEmpty ? wk.first : '05:20'))
              .toString(),
      lastTrain:
          (json['lastTrain'] ??
                  json['last_train'] ??
                  (wk.isNotEmpty ? wk.last : '23:40'))
              .toString(),
      weekdayTimes: wk,
      weekendTimes: we,
      updatedAt: rawUpdated,
    );
  }
}

class SubwayRouteLeg {
  final String lineId;
  final String lineName;
  final String lineColorHex;
  final String fromStation;
  final String toStation;
  final int stopCount;
  final int rideMinutes;
  final int transferWalkMinutes;
  final int transferWaitMinutes;

  const SubwayRouteLeg({
    required this.lineId,
    required this.lineName,
    required this.lineColorHex,
    required this.fromStation,
    required this.toStation,
    required this.stopCount,
    required this.rideMinutes,
    this.transferWalkMinutes = 0,
    this.transferWaitMinutes = 0,
  });

  String get fromDisplay =>
      fromStation.endsWith('역') ? fromStation : '$fromStation역';
  String get toDisplay =>
      toStation.endsWith('역') ? toStation : '$toStation역';

  int get transferSubtotal => transferWalkMinutes + transferWaitMinutes;
}

class SubwayRouteEstimate {
  final String departureStationCanon;
  final String arrivalStationCanon;
  final int totalMinutes;
  final int inVehicleMinutes;
  final int transferWalkTotalMinutes;
  final int transferWaitTotalMinutes;
  final int transferCount;
  final bool isOffPeakAdjusted;
  final bool usesArexExpress;
  final int estimatedFare;
  final List<SubwayRouteLeg> legs;
  final SubwayTimetableRecord? departureTimetable;
  final SubwayTimetableRecord? arexLegTimetable;
  final String firstTrainHm;
  final String lastTrainHm;
  final String timetableUpdatedAt;

  const SubwayRouteEstimate({
    required this.departureStationCanon,
    required this.arrivalStationCanon,
    required this.totalMinutes,
    required this.inVehicleMinutes,
    required this.transferWalkTotalMinutes,
    required this.transferWaitTotalMinutes,
    required this.transferCount,
    required this.isOffPeakAdjusted,
    required this.usesArexExpress,
    required this.estimatedFare,
    required this.legs,
    this.departureTimetable,
    this.arexLegTimetable,
    required this.firstTrainHm,
    required this.lastTrainHm,
    required this.timetableUpdatedAt,
  });

  String get departureDisplay => departureStationCanon.endsWith('역')
      ? departureStationCanon
      : '$departureStationCanon역';

  String get arrivalDisplay => arrivalStationCanon.endsWith('역')
      ? arrivalStationCanon
      : '$arrivalStationCanon역';

  int get transferMinutes =>
      transferWalkTotalMinutes + transferWaitTotalMinutes;

  String get routeSummary {
    if (legs.isEmpty) return '$departureDisplay → $arrivalDisplay';
    if (legs.length == 1) {
      final only = legs.first;
      return '${only.lineName} ${only.fromDisplay} (무환승 직결)';
    }
    final buf = <String>[];
    for (int i = 0; i < legs.length; i++) {
      final leg = legs[i];
      if (i == 0) {
        buf.add('${leg.lineName} ${leg.fromDisplay}');
      } else {
        buf.add('${leg.fromDisplay}(${leg.lineName} 환승)');
      }
    }
    return buf.join(' → ');
  }

  String get breakdownSummary {
    if (transferMinutes <= 0) {
      return '무환승 열차 주행 약 $inVehicleMinutes분';
    }
    final offPeakNote = isOffPeakAdjusted ? ' · 새벽/야간 배차 반영' : '';
    return '열차 주행 $inVehicleMinutes분 + 환승·대기 $transferMinutes분'
        '(도보 $transferWalkTotalMinutes분·대기 $transferWaitTotalMinutes분$offPeakNote)';
  }
}

class _NeighborEdge {
  final String toStation;
  final int minutes;

  const _NeighborEdge(this.toStation, this.minutes);
}

class _NodeStep {
  final String station;
  final String lineId;
  final int cost;
  final int walkFromPrev;
  final int waitFromPrev;
  final int rideFromPrev;
  final String? prevKey;

  const _NodeStep({
    required this.station,
    required this.lineId,
    required this.cost,
    this.walkFromPrev = 0,
    this.waitFromPrev = 0,
    this.rideFromPrev = 0,
    this.prevKey,
  });
}

/// 수도권 전철 + 공항철도(AREX) 역간 최단시간 다익스트라 엔진 & Supabase 주간 시간표 동기화 서비스
class SubwayRouteService {
  static final SubwayRouteService instance = SubwayRouteService._();
  SubwayRouteService._();

  static const List<String> categoryFilters = [
    '전체',
    '공항철도',
    '1~4호선',
    '5~8호선',
    '9호선',
    '신분당·수인분당',
    '경의중앙·GTX',
    '인천·김포·서해',
  ];

  bool _loaded = false;
  bool _supabaseSynced = false;
  String _updatedAt = '2027-01-01';

  final Map<String, SubwayLineMeta> _lines = {};
  // lineId -> station -> List<_NeighborEdge>
  final Map<String, Map<String, List<_NeighborEdge>>> _adj = {};
  // station -> List<lineId>
  final Map<String, List<String>> _stationLines = {};
  // "station|fromLine|toLine" -> walkMin
  final Map<String, int> _transferWalkMap = {};
  // stationKey -> SubwayTimetableRecord
  final Map<String, SubwayTimetableRecord> _timetables = {};
  List<SubwayStationInfo> _allStations = [];

  bool get isLoaded => _loaded;
  bool get isSupabaseSynced => _supabaseSynced;

  String get formattedUpdatedAt =>
      _updatedAt.length >= 10
          ? _updatedAt.substring(0, 10).replaceAll('-', '.')
          : '2027.01.01';

  static String canonicalStationName(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    // "신논현역·강남역" 또는 "합정역(2호선)" 같은 복합 표기에서 첫 역명 추출
    s = s.replaceAll(RegExp(r'\(.*?\)'), '').trim();
    if (s.contains('·')) s = s.split('·').first.trim();
    if (s.contains('/')) s = s.split('/').first.trim();
    if (s.contains(' ')) s = s.split(' ').first.trim();
    if (s == '서울' || s == '서울역') return '서울역';
    if (s.endsWith('역') && s.length >= 2) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  static String formatDisplayName(String raw) {
    final c = canonicalStationName(raw);
    if (c.isEmpty) return raw;
    return c.endsWith('역') ? c : '$c역';
  }

  Future<void> initialize({bool syncRemote = true}) async {
    if (!_loaded) {
      final byteData = await rootBundle.load(
        'assets/data/metro_subway_network.json',
      );
      final jsonStr = utf8.decode(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
      );
      _ingestDatasetJson(jsonStr);
    }
    if (syncRemote && AppConfig.isSupabaseConfigured && !_supabaseSynced) {
      await syncWeeklyTimetablesFromSupabase();
    }
  }

  void _ensureLoadedSyncFallback() {
    if (_loaded || kIsWeb) return;
    final candidates = [
      'assets/data/metro_subway_network.json',
      'app/assets/data/metro_subway_network.json',
    ];
    for (final p in candidates) {
      final f = File(p);
      if (f.existsSync()) {
        _ingestDatasetJson(f.readAsStringSync());
        return;
      }
    }
  }

  void _ingestDatasetJson(String jsonStr) {
    final data = jsonDecode(jsonStr) as Map<String, dynamic>;
    _lines.clear();
    _adj.clear();
    _stationLines.clear();
    _transferWalkMap.clear();
    _timetables.clear();

    _updatedAt = (data['updatedAt'] ?? '2027-01-01').toString();

    for (final raw in (data['lines'] as List<dynamic>? ?? [])) {
      final meta = SubwayLineMeta.fromJson(Map<String, dynamic>.from(raw as Map));
      _lines[meta.id] = meta;
      _adj[meta.id] = {};
    }

    void addDirEdge(String lineId, String from, String to, int min) {
      final lineAdj = _adj.putIfAbsent(lineId, () => {});
      final list = lineAdj.putIfAbsent(from, () => []);
      if (!list.any((e) => e.toStation == to)) {
        list.add(_NeighborEdge(to, min));
      }
      final stLines = _stationLines.putIfAbsent(from, () => []);
      if (!stLines.contains(lineId)) {
        stLines.add(lineId);
      }
    }

    for (final rawBranch in (data['branches'] as List<dynamic>? ?? [])) {
      final b = Map<String, dynamic>.from(rawBranch as Map);
      final lineId = (b['lineId'] ?? '').toString();
      for (final rawEdge in (b['edges'] as List<dynamic>? ?? [])) {
        final e = rawEdge as List<dynamic>;
        if (e.length < 3) continue;
        final u = canonicalStationName(e[0].toString());
        final v = canonicalStationName(e[1].toString());
        final min = (e[2] as num).toInt();
        addDirEdge(lineId, u, v, min);
        addDirEdge(lineId, v, u, min);
      }
    }

    for (final rawOv in (data['transferWalkOverrides'] as List<dynamic>? ?? [])) {
      final ov = Map<String, dynamic>.from(rawOv as Map);
      final st = canonicalStationName((ov['station'] ?? '').toString());
      final from = (ov['from'] ?? '').toString();
      final to = (ov['to'] ?? '').toString();
      final w = (ov['walkMin'] as num?)?.toInt() ?? 5;
      _transferWalkMap['$st|$from|$to'] = w;
      _transferWalkMap['$st|$to|$from'] = w;
    }

    for (final rawT in (data['timetables'] as List<dynamic>? ?? [])) {
      final rec = SubwayTimetableRecord.fromJson(
        Map<String, dynamic>.from(rawT as Map),
      );
      if (rec.stationKey.isNotEmpty) {
        _timetables[rec.stationKey] = rec;
      }
    }

    _rebuildStationDirectory();
    _loaded = true;
  }

  void _rebuildStationDirectory() {
    final stations = <SubwayStationInfo>[];
    for (final entry in _stationLines.entries) {
      final stName = entry.key;
      if (stName.contains('인천공항')) continue;
      final lIds = entry.value;
      final lNames = <String>[];
      final cats = <String>[];
      for (final id in lIds) {
        final meta = _lines[id];
        if (meta != null) {
          if (!lNames.contains(meta.name)) lNames.add(meta.name);
          if (!cats.contains(meta.category)) cats.add(meta.category);
        }
      }
      stations.add(
        SubwayStationInfo(
          stationName: stName,
          lineIds: List.unmodifiable(lIds),
          lineNames: List.unmodifiable(lNames),
          categories: List.unmodifiable(cats),
        ),
      );
    }

    // 공항철도 직결역 -> 주요 환승 거점역 -> 가나다순 정렬
    const priorityOrder = [
      '서울역',
      '홍대입구',
      '공덕',
      '김포공항',
      '마곡나루',
      '디지털미디어시티',
      '신논현',
      '강남',
      '잠실',
      '여의도',
      '고속터미널',
      '당산',
      '합정',
      '사당',
      '신도림',
      '건대입구',
      '왕십리',
      '청량리',
      '판교',
      '계양',
      '검암',
      '청라국제도시',
      '운서',
      '부평',
      '수원',
    ];

    stations.sort((a, b) {
      final pa = priorityOrder.indexOf(a.stationName);
      final pb = priorityOrder.indexOf(b.stationName);
      if (pa >= 0 && pb >= 0) return pa.compareTo(pb);
      if (pa >= 0) return -1;
      if (pb >= 0) return 1;
      final aArex = a.hasArexAllStop ? 0 : 1;
      final bArex = b.hasArexAllStop ? 0 : 1;
      if (aArex != bArex) return aArex.compareTo(bArex);
      return a.stationName.compareTo(b.stationName);
    });
    _allStations = List.unmodifiable(stations);
  }

  /// Supabase `subway_timetables` 테이블(매주 1회 GitHub Actions 자동 갱신)에서 최신 지하철 시간표 병합
  Future<void> syncWeeklyTimetablesFromSupabase() async {
    if (!AppConfig.isSupabaseConfigured) return;
    final base = AppConfig.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final headers = {
      'apikey': AppConfig.supabaseAnonKey.trim(),
      'Authorization': 'Bearer ${AppConfig.supabaseAnonKey.trim()}',
      'Content-Type': 'application/json',
    };

    try {
      final uri = Uri.parse(
        '$base/rest/v1/subway_timetables?select=*&limit=500',
      );
      final res = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
        if (rows.isNotEmpty) {
          String newestDate = _updatedAt;
          for (final raw in rows) {
            final rec = SubwayTimetableRecord.fromJson(
              Map<String, dynamic>.from(raw as Map),
            );
            if (rec.stationKey.isNotEmpty && rec.weekdayTimes.isNotEmpty) {
              _timetables[rec.stationKey] = rec;
              if (rec.updatedAt.length >= 10) {
                final ymd = rec.updatedAt.substring(0, 10);
                if (ymd.compareTo(newestDate) > 0) {
                  newestDate = ymd;
                }
              }
            }
          }
          _updatedAt = newestDate;
          _supabaseSynced = true;
        }
      }
    } catch (_) {
      // 오프라인 또는 테이블 생성 전에는 내장 공식 데이터셋을 그대로 사용
    }
  }

  List<SubwayStationInfo> get allStations {
    _ensureLoadedSyncFallback();
    return _allStations;
  }

  List<SubwayStationInfo> searchStations({
    String query = '',
    String categoryFilter = '전체',
  }) {
    _ensureLoadedSyncFallback();
    final qRaw = query.trim().toLowerCase();
    final qCanon = canonicalStationName(query).toLowerCase();

    return _allStations.where((st) {
      if (categoryFilter != '전체' && !st.categories.contains(categoryFilter)) {
        return false;
      }
      if (qRaw.isEmpty) return true;
      final nameLower = st.stationName.toLowerCase();
      final dispLower = st.displayName.toLowerCase();
      return nameLower.contains(qRaw) ||
          dispLower.contains(qRaw) ||
          (qCanon.isNotEmpty && nameLower.contains(qCanon)) ||
          st.lineNames.any((ln) => ln.toLowerCase().contains(qRaw));
    }).toList();
  }

  SubwayStationInfo? findStation(String rawName) {
    _ensureLoadedSyncFallback();
    final canon = canonicalStationName(rawName);
    if (canon.isEmpty) return null;
    final exact = _allStations
        .where((s) => s.stationName == canon)
        .firstOrNull;
    if (exact != null) return exact;
    return _allStations
        .where(
          (s) => s.stationName.contains(canon) || canon.contains(s.stationName),
        )
        .firstOrNull;
  }

  SubwayTimetableRecord? findTimetableForStation(
    String rawStationName, {
    bool preferExpress = false,
  }) {
    _ensureLoadedSyncFallback();
    final canon = canonicalStationName(rawStationName);
    if (canon.isEmpty) return null;

    if (preferExpress && _timetables.containsKey('AREX_EXP_$canon')) {
      return _timetables['AREX_EXP_$canon'];
    }
    if (_timetables.containsKey('AREX_ALL_$canon')) {
      return _timetables['AREX_ALL_$canon'];
    }
    if (_timetables.containsKey('L9_EXP_$canon')) {
      return _timetables['L9_EXP_$canon'];
    }
    return _timetables.values
        .where((t) => t.stationName == canon)
        .firstOrNull;
  }

  static String _lineFamily(String lineId) {
    if (lineId == 'L9' || lineId == 'L9_EXP') return 'L9';
    return lineId;
  }

  /// 출발 지하철역 -> 인천공항1터미널역 / 인천공항2터미널역 다익스트라 최단시간 및 역별 차등 환승시간 계산
  SubwayRouteEstimate? estimateRoute({
    required String departureStation,
    required AirportTerminal terminal,
    bool useArexExpress = false,
    DateTime? targetArrivalTime,
  }) {
    _ensureLoadedSyncFallback();
    if (!_loaded) return null;

    final startInfo = findStation(departureStation);
    if (startInfo == null) return null;
    final startCanon = startInfo.stationName;
    final goalCanon = terminal == AirportTerminal.t2
        ? '인천공항2터미널'
        : '인천공항1터미널';

    // 목표 공항 도착 시각을 기준으로 새벽(05:00~06:20) 또는 심야(21:30 이후) 배차 여유 판별
    bool isOffPeak = false;
    if (targetArrivalTime != null) {
      final approxBoard = targetArrivalTime.subtract(
        const Duration(minutes: 65),
      );
      final mins = approxBoard.hour * 60 + approxBoard.minute;
      if (mins < 6 * 60 + 20 || mins >= 21 * 60 + 30) {
        isOffPeak = true;
      }
    }

    final dist = <String, _NodeStep>{};
    final visited = <String>{};

    final startLines = _stationLines[startCanon] ?? const [];
    for (final lineId in startLines) {
      if (lineId == 'AREX_EXP' && !useArexExpress) continue;
      if (lineId == 'AREX' &&
          useArexExpress &&
          startCanon == '서울역' &&
          startLines.contains('AREX_EXP')) {
        continue;
      }
      final key = '$startCanon|$lineId';
      dist[key] = _NodeStep(station: startCanon, lineId: lineId, cost: 0);
    }

    if (dist.isEmpty) return null;

    String? bestGoalKey;

    while (true) {
      String? curKey;
      int bestCost = 1 << 29;
      for (final entry in dist.entries) {
        if (!visited.contains(entry.key) && entry.value.cost < bestCost) {
          bestCost = entry.value.cost;
          curKey = entry.key;
        }
      }
      if (curKey == null) break;
      visited.add(curKey);

      final cur = dist[curKey]!;
      if (cur.station == goalCanon) {
        bestGoalKey = curKey;
        break;
      }

      // 1) 동일 노선 인접 역 주행
      final neighbors = _adj[cur.lineId]?[cur.station] ?? const [];
      for (final nb in neighbors) {
        final nextKey = '${nb.toStation}|${cur.lineId}';
        if (visited.contains(nextKey)) continue;
        final newCost = cur.cost + nb.minutes;
        final prevBest = dist[nextKey]?.cost ?? (1 << 29);
        if (newCost < prevBest) {
          dist[nextKey] = _NodeStep(
            station: nb.toStation,
            lineId: cur.lineId,
            cost: newCost,
            rideFromPrev: nb.minutes,
            prevKey: curKey,
          );
        }
      }

      // 2) 동일 역사 내 타 노선 환승 (역별 실측 환승 통로 보행 + 갈아타는 노선 평균 배차 대기)
      final linesHere = _stationLines[cur.station] ?? const [];
      for (final nextLineId in linesHere) {
        if (nextLineId == cur.lineId) continue;
        if (nextLineId == 'AREX_EXP' && !useArexExpress) continue;

        final nextKey = '${cur.station}|$nextLineId';
        if (visited.contains(nextKey)) continue;

        final walkMin =
            _transferWalkMap['${cur.station}|${cur.lineId}|$nextLineId'] ?? 5;
        final baseWait = _lines[nextLineId]?.waitMin ?? 4;
        final sameLineExpressSwitch =
            _lineFamily(cur.lineId) == _lineFamily(nextLineId);
        final waitMin = sameLineExpressSwitch
            ? 3 + (isOffPeak ? 2 : 0)
            : baseWait + (isOffPeak ? 3 : 0);

        final newCost = cur.cost + walkMin + waitMin;
        final prevBest = dist[nextKey]?.cost ?? (1 << 29);
        if (newCost < prevBest) {
          dist[nextKey] = _NodeStep(
            station: cur.station,
            lineId: nextLineId,
            cost: newCost,
            walkFromPrev: walkMin,
            waitFromPrev: waitMin,
            prevKey: curKey,
          );
        }
      }
    }

    if (bestGoalKey == null) return null;

    // 경로 역추적
    final chain = <_NodeStep>[];
    String? cursor = bestGoalKey;
    while (cursor != null) {
      final step = dist[cursor]!;
      chain.add(step);
      cursor = step.prevKey;
    }
    final ordered = chain.reversed.toList();

    // 노선 구간(SubwayRouteLeg) 단위로 병합
    final legs = <SubwayRouteLeg>[];
    String segLineId = ordered.first.lineId;
    String segStartStation = ordered.first.station;
    String segLastStation = ordered.first.station;
    int segStops = 0;
    int segRideMin = 0;
    int pendingWalk = 0;
    int pendingWait = 0;

    for (int i = 1; i < ordered.length; i++) {
      final step = ordered[i];
      if (step.lineId == segLineId) {
        segRideMin += step.rideFromPrev;
        segStops += 1;
        segLastStation = step.station;
      } else {
        if (segStops > 0) {
          final meta = _lines[segLineId];
          legs.add(
            SubwayRouteLeg(
              lineId: segLineId,
              lineName: meta?.name ?? segLineId,
              lineColorHex: meta?.colorHex ?? '#0090D2',
              fromStation: segStartStation,
              toStation: segLastStation,
              stopCount: segStops,
              rideMinutes: segRideMin,
              transferWalkMinutes: pendingWalk,
              transferWaitMinutes: pendingWait,
            ),
          );
          pendingWalk = 0;
          pendingWait = 0;
        }
        segLineId = step.lineId;
        segStartStation = step.station;
        segLastStation = step.station;
        segStops = 0;
        segRideMin = 0;
        pendingWalk += step.walkFromPrev;
        pendingWait += step.waitFromPrev;
      }
    }

    if (segStops > 0) {
      final meta = _lines[segLineId];
      legs.add(
        SubwayRouteLeg(
          lineId: segLineId,
          lineName: meta?.name ?? segLineId,
          lineColorHex: meta?.colorHex ?? '#0090D2',
          fromStation: segStartStation,
          toStation: segLastStation,
          stopCount: segStops,
          rideMinutes: segRideMin,
          transferWalkMinutes: pendingWalk,
          transferWaitMinutes: pendingWait,
        ),
      );
    }

    final inVehicleTotal = legs.fold<int>(0, (s, l) => s + l.rideMinutes);
    final walkTotal = legs.fold<int>(0, (s, l) => s + l.transferWalkMinutes);
    final waitTotal = legs.fold<int>(0, (s, l) => s + l.transferWaitMinutes);
    final totalMin = inVehicleTotal + walkTotal + waitTotal;

    int realTransfers = 0;
    for (int i = 1; i < legs.length; i++) {
      if (_lineFamily(legs[i - 1].lineId) != _lineFamily(legs[i].lineId)) {
        realTransfers++;
      }
    }

    final usesExpress = legs.any((l) => l.lineId == 'AREX_EXP');
    final depTable = _resolveLegTimetable(
      legs.isNotEmpty ? legs.first.lineId : '',
      startCanon,
    );
    final arexLeg = legs
        .where((l) => l.lineId == 'AREX' || l.lineId == 'AREX_EXP')
        .firstOrNull;
    final arexTable = arexLeg != null
        ? _resolveLegTimetable(arexLeg.lineId, arexLeg.fromStation)
        : null;

    int fare;
    if (usesExpress) {
      fare = legs.length > 1 ? 12550 : 11000;
    } else if (legs.length == 1 && depTable != null) {
      fare = terminal == AirportTerminal.t2 ? depTable.fareT2 : depTable.fareT1;
    } else {
      final baseFare =
          4150 +
          (inVehicleTotal > 45 ? ((inVehicleTotal - 45) ~/ 15) * 200 : 0);
      final clampedT1 = baseFare.clamp(3950, 5450);
      fare = terminal == AirportTerminal.t2 ? clampedT1 + 600 : clampedT1;
    }

    final firstLineMeta = legs.isNotEmpty ? _lines[legs.first.lineId] : null;
    final firstHm = depTable?.firstTrain ?? firstLineMeta?.firstHm ?? '05:20';
    final lastHm = depTable?.lastTrain ?? firstLineMeta?.lastHm ?? '23:45';

    return SubwayRouteEstimate(
      departureStationCanon: startCanon,
      arrivalStationCanon: goalCanon,
      totalMinutes: totalMin,
      inVehicleMinutes: inVehicleTotal,
      transferWalkTotalMinutes: walkTotal,
      transferWaitTotalMinutes: waitTotal,
      transferCount: realTransfers,
      isOffPeakAdjusted: isOffPeak && legs.length > 1,
      usesArexExpress: usesExpress,
      estimatedFare: fare,
      legs: List.unmodifiable(legs),
      departureTimetable: depTable,
      arexLegTimetable: arexTable,
      firstTrainHm: firstHm,
      lastTrainHm: lastHm,
      timetableUpdatedAt:
          depTable?.formattedUpdatedAt ??
          arexTable?.formattedUpdatedAt ??
          formattedUpdatedAt,
    );
  }

  SubwayTimetableRecord? _resolveLegTimetable(
    String lineId,
    String stationCanon,
  ) {
    if (lineId == 'AREX_EXP') return _timetables['AREX_EXP_$stationCanon'];
    if (lineId == 'AREX') return _timetables['AREX_ALL_$stationCanon'];
    if (lineId == 'L9_EXP') return _timetables['L9_EXP_$stationCanon'];
    return null;
  }

  /// 네이버 지도 / 웹 대중교통 길찾기 직결 URL (출발역 -> 인천공항 터미널역)
  static String buildTransitCheckUrl({
    required String departureStation,
    required AirportTerminal terminal,
  }) {
    final dep = formatDisplayName(departureStation);
    final arr = terminal == AirportTerminal.t2
        ? '인천공항2터미널역'
        : '인천공항1터미널역';
    final query = Uri.encodeComponent('$dep에서 $arr 지하철 길찾기');
    return 'https://m.search.naver.com/search.naver?query=$query';
  }
}
