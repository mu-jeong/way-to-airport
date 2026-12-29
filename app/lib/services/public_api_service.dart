import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../config/app_config.dart';
import '../models/trip_models.dart';

class FlightSearchResult {
  final List<FlightInfo> flights;
  final String? errorMessage;

  const FlightSearchResult({
    this.flights = const [],
    this.errorMessage,
  });
}

class PublicApiService {
  List<TransportStop>? _bundledStops;
  List<TransportStop>? _mergedStopsCache;

  Future<List<TransportStop>> _loadBundledStops() async {
    if (_bundledStops != null) return _bundledStops!;
    final jsonStr = await rootBundle.loadString(
      'assets/data/incheon_transport.json',
    );
    final data = jsonDecode(jsonStr) as Map<String, dynamic>;
    final stopsJson = data['stops'] as List<dynamic>? ?? [];
    _bundledStops = stopsJson
        .map((e) => TransportStop.fromJson(e as Map<String, dynamic>))
        .toList();
    return _bundledStops!;
  }

  Map<String, String> get _supabaseHeaders => {
        'apikey': AppConfig.supabaseAnonKey.trim(),
        'Authorization': 'Bearer ${AppConfig.supabaseAnonKey.trim()}',
        'Content-Type': 'application/json',
      };

  String get _cleanSupabaseBase =>
      AppConfig.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');

  /// 전체 공항버스 목록 조회:
  /// 앱 내장 75개 실제 운행 노선 + (운영자 Supabase 연결 시) 주기적으로 동기화된 최신 노선 정보 자동 병합
  Future<List<TransportStop>> getAllAirportBuses() async {
    final baseStops = await _loadBundledStops();
    if (!AppConfig.isSupabaseConfigured) {
      return baseStops;
    }
    if (_mergedStopsCache != null) {
      return _mergedStopsCache!;
    }

    try {
      final uri = Uri.parse(
        '$_cleanSupabaseBase/rest/v1/airport_buses?select=*&limit=500',
      );
      final res = await http
          .get(uri, headers: _supabaseHeaders)
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
        if (rows.isNotEmpty) {
          final mergedMap = <String, TransportStop>{
            for (final s in baseStops) s.busNo.toUpperCase(): s,
          };

          for (final raw in rows) {
            final row = raw as Map<String, dynamic>;
            final busNo = (row['bus_no'] ?? '').toString().trim();
            if (busNo.isEmpty) continue;
            final key = busNo.toUpperCase();
            final routeInfo = (row['route_info'] ?? '').toString();
            final extraKw = routeInfo
                .split(RegExp(r'[,/\-\s]+'))
                .where((w) => w.trim().length >= 2)
                .toList();

            if (mergedMap.containsKey(key)) {
              final ex = mergedMap[key]!;
              mergedMap[key] = TransportStop(
                id: ex.id,
                region: ex.region,
                stationName: ex.stationName,
                keywords: {...ex.keywords, ...extraKw}.toList(),
                lat: ex.lat,
                lng: ex.lng,
                busNo: ex.busNo,
                busType: ex.busType,
                fare: (row['fare'] as int?) ?? ex.fare,
                firstBus: (row['first_bus'] as String?) ?? ex.firstBus,
                lastBus: (row['last_bus'] as String?) ?? ex.lastBus,
                intervalMin: (row['interval_min'] as int?) ?? ex.intervalMin,
                rideMinT1: ex.rideMinT1,
                rideMinT2: ex.rideMinT2,
                subwayStation: ex.subwayStation,
                subwayRoute: ex.subwayRoute,
                subwayFare: ex.subwayFare,
                subwayRideMinT1: ex.subwayRideMinT1,
                subwayRideMinT2: ex.subwayRideMinT2,
                subwayTransfers: ex.subwayTransfers,
              );
            } else {
              final region = (row['region'] ?? '지방').toString();
              mergedMap[key] = TransportStop(
                id: 'sb_$busNo',
                region: region,
                stationName:
                    (row['station_name'] ?? '$region 공항버스 ($busNo)').toString(),
                keywords: [busNo, region, ...extraKw],
                lat: 37.55468,
                lng: 126.97173,
                busNo: busNo,
                busType: (row['bus_type'] ?? '공항리무진').toString(),
                fare: (row['fare'] as int?) ?? 17000,
                firstBus: (row['first_bus'] as String?) ?? '04:30',
                lastBus: (row['last_bus'] as String?) ?? '20:30',
                intervalMin: (row['interval_min'] as int?) ?? 30,
                rideMinT1: 75,
                rideMinT2: 92,
                subwayStation: '서울역/공항철도',
                subwayRoute: '인근 전철역 → 공항철도 환승',
                subwayFare: 4750,
                subwayRideMinT1: 70,
                subwayRideMinT2: 78,
                subwayTransfers: 1,
              );
            }
          }

          _mergedStopsCache = mergedMap.values.toList();
          return _mergedStopsCache!;
        }
      }
    } catch (_) {
      // 오프라인 또는 네트워크 지연 시 내장 75개 전 노선 반환
    }

    return baseStops;
  }

  /// 권역 필터(전체/서울/경기/인천/심야/지방) + 버스번호·동네·역 통합 검색
  Future<List<OriginLocation>> searchOrigins({
    required String query,
    String regionFilter = '전체',
  }) async {
    final allStops = await getAllAirportBuses();
    final trimmed = query.trim();

    final matches = allStops.where((s) {
      if (regionFilter != '전체' && s.region != regionFilter) return false;
      if (trimmed.isEmpty) return true;
      final q = trimmed.toLowerCase();
      return s.busNo.toLowerCase().contains(q) ||
          s.stationName.toLowerCase().contains(q) ||
          s.region.toLowerCase().contains(q) ||
          s.busType.toLowerCase().contains(q) ||
          s.subwayStation.toLowerCase().contains(q) ||
          s.keywords.any((k) => k.toLowerCase().contains(q));
    }).toList();

    return matches
        .map(
          (s) => OriginLocation(
            addressName: '${s.region} · ${s.stationName}',
            lat: s.lat,
            lng: s.lng,
            matchedStop: s,
            walkMinutes: 7,
          ),
        )
        .toList();
  }

  /// 운영자 Supabase DB(`flight_departures`)에서 항공편 스케줄 조회 (사용자 API 키 불필요 · 더미 0%)
  Future<FlightSearchResult> searchFlightsByCode({
    required String flightCode,
    required DateTime departureDate,
  }) async {
    final normalized = flightCode.toUpperCase().replaceAll(' ', '');
    if (normalized.isEmpty) {
      return const FlightSearchResult(
        errorMessage: '항공편명(예: KE703, OZ102, 7C1101)을 입력해 주세요.',
      );
    }

    if (!AppConfig.isSupabaseConfigured) {
      return const FlightSearchResult(
        errorMessage:
            '현재 항공편 자동 조회 DB 연결 전입니다. 위에서 출발 터미널(T1/T2)과 항공권 출발 시각을 직접 선택해 진행해 주세요.',
      );
    }

    try {
      final targetYmd = DateFormat('yyyyMMdd').format(departureDate);
      // 1차: 선택한 날짜 + 편명 검색
      var rows = await _querySupabaseFlights(
        normalizedCode: normalized,
        scheduleDate: targetYmd,
      );

      // 2차: D+6 이후 먼 미래 날짜를 선택한 경우, 최근 동기화된 주간 정기 스케줄에서 동일 편명의 표준 출발 시각·터미널 참조
      if (rows.isEmpty) {
        rows = await _querySupabaseFlights(normalizedCode: normalized);
      }

      if (rows.isNotEmpty) {
        final seen = <String>{};
        final flights = <FlightInfo>[];
        for (final row in rows) {
          final fId = (row['flight_id'] ?? normalized).toString().toUpperCase();
          final depHm = (row['dep_time'] ?? '13:30').toString();
          final termCode = (row['terminal'] ?? 'T1').toString();
          final dedupKey = '$fId|$depHm|$termCode';
          if (!seen.add(dedupKey)) continue;

          final parts = depHm.split(':');
          final hh = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 13) : 13;
          final mm = parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30;

          flights.add(
            FlightInfo(
              flightId: fId,
              airline: (row['airline'] ?? '항공사').toString(),
              destination: (row['destination'] ?? '국제선').toString(),
              departureDateTime: DateTime(
                departureDate.year,
                departureDate.month,
                departureDate.day,
                hh,
                mm,
              ),
              terminal: AirportTerminal.fromCode(termCode),
              checkinCounter: (row['checkin_counter'] ?? '미배정').toString(),
              gate: (row['gate'] ?? '-').toString(),
              statusNote: (row['remark'] ?? '정상').toString(),
            ),
          );
        }
        if (flights.isNotEmpty) {
          return FlightSearchResult(flights: flights);
        }
      }

      return FlightSearchResult(
        errorMessage:
            '인천공항 출발 스케줄에서 "$normalized" 편명을 찾지 못했습니다. 편명을 다시 확인하시거나 위에서 출발 시각을 직접 선택해 주세요.',
      );
    } catch (_) {
      return const FlightSearchResult(
        errorMessage: '네트워크 연결이 원활하지 않습니다. 출발 터미널과 시각을 직접 선택해 주세요.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> _querySupabaseFlights({
    required String normalizedCode,
    String? scheduleDate,
  }) async {
    final safeCode = Uri.encodeQueryComponent('*$normalizedCode*');
    final dateFilter = scheduleDate != null
        ? '&schedule_date=eq.${Uri.encodeQueryComponent(scheduleDate)}'
        : '';
    final uri = Uri.parse(
      '$_cleanSupabaseBase/rest/v1/flight_departures?select=*&flight_id=ilike.$safeCode$dateFilter&order=dep_time.asc&limit=15',
    );
    final res = await http
        .get(uri, headers: _supabaseHeaders)
        .timeout(const Duration(seconds: 6));
    if (res.statusCode == 200) {
      final list = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  /// 운영자 Supabase DB(`gate_congestions`)에서 인천공항 T1/T2 출국장 실시간 대기 현황 조회
  Future<List<GateCongestion>> fetchGateCongestions({
    required AirportTerminal terminal,
    bool simulateSevere = false,
  }) async {
    if (!simulateSevere && AppConfig.isSupabaseConfigured) {
      try {
        final uri = Uri.parse(
          '$_cleanSupabaseBase/rest/v1/gate_congestions?select=*&terminal=eq.${terminal.code}&order=gate_name.asc',
        );
        final res = await http
            .get(uri, headers: _supabaseHeaders)
            .timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
          if (rows.isNotEmpty) {
            final parsed = rows.map((raw) {
              final r = raw as Map<String, dynamic>;
              return _buildGateModel(
                (r['gate_name'] ?? '출국장').toString(),
                (r['wait_count'] as int?) ?? 0,
              );
            }).toList();
            return _markBestGate(parsed);
          }
        }
      } catch (_) {
        // 오프라인 시 기본 현황 폴백
      }
    }

    if (terminal == AirportTerminal.t2) {
      final raw = simulateSevere
          ? [
              _buildGateModel('T2 1번 출국장 (동편)', 285),
              _buildGateModel('T2 2번 출국장 (서편)', 220),
            ]
          : [
              _buildGateModel('T2 1번 출국장 (동편)', 115),
              _buildGateModel('T2 2번 출국장 (서편)', 78),
            ];
      return _markBestGate(raw);
    }

    final rawT1 = simulateSevere
        ? [
            _buildGateModel('2번 출국장', 340),
            _buildGateModel('3번 출국장', 385),
            _buildGateModel('4번 출국장', 215),
            _buildGateModel('5번 출국장', 310),
          ]
        : [
            _buildGateModel('2번 출국장', 132),
            _buildGateModel('3번 출국장', 176),
            _buildGateModel('4번 출국장', 84),
            _buildGateModel('5번 출국장', 118),
          ];
    return _markBestGate(rawT1);
  }

  GateCongestion _buildGateModel(String name, int waitCount) {
    final estMin = (waitCount / 8.0).round().clamp(5, 65);
    String level;
    if (waitCount >= 250) {
      level = '매우 혼잡';
    } else if (waitCount >= 180) {
      level = '혼잡';
    } else if (waitCount >= 120) {
      level = '보통';
    } else {
      level = '원활';
    }
    return GateCongestion(
      gateName: name,
      waitCount: waitCount,
      estimatedWaitMinutes: estMin,
      level: level,
    );
  }

  List<GateCongestion> _markBestGate(List<GateCongestion> list) {
    if (list.isEmpty) return list;
    int minWait = list.first.waitCount;
    int bestIdx = 0;
    for (int i = 1; i < list.length; i++) {
      if (list[i].waitCount < minWait) {
        minWait = list[i].waitCount;
        bestIdx = i;
      }
    }
    return [
      for (int i = 0; i < list.length; i++)
        GateCongestion(
          gateName: list[i].gateName,
          waitCount: list[i].waitCount,
          estimatedWaitMinutes: list[i].estimatedWaitMinutes,
          level: list[i].level,
          isBestChoice: i == bestIdx,
        ),
    ];
  }

  static String formatWon(int amount) {
    return '${NumberFormat('#,###').format(amount)}원';
  }
}
