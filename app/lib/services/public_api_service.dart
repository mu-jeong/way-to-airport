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

class _ParsedApiBusMeta {
  final List<String> routeStops;
  final List<String> t1Weekday;
  final List<String> t1Weekend;
  final List<String> t2Weekday;
  final List<String> t2Weekend;
  final String t1RideLo;
  final String t2RideLo;
  final String company;
  final String updatedAt;
  final String? officialUrl;
  final String? officialLabel;
  final List<CityStopTimetable> cityTimetables;

  const _ParsedApiBusMeta({
    this.routeStops = const [],
    this.t1Weekday = const [],
    this.t1Weekend = const [],
    this.t2Weekday = const [],
    this.t2Weekend = const [],
    this.t1RideLo = '',
    this.t2RideLo = '',
    this.company = '',
    this.updatedAt = '',
    this.officialUrl,
    this.officialLabel,
    this.cityTimetables = const [],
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

  List<String> _parseTimeArray(String raw) {
    if (raw.trim().isEmpty) return [];
    final matches = RegExp(r'(\d{2}):?(\d{2})').allMatches(raw);
    final formatted = <String>[];
    final seen = <String>{};
    for (final m in matches) {
      var hh = int.tryParse(m.group(1)!) ?? 0;
      final mm = m.group(2)!;
      if (hh == 24) hh = 0;
      final str = '${hh.toString().padLeft(2, '0')}:$mm';
      if (seen.add(str)) {
        formatted.add(str);
      }
    }
    formatted.sort();
    return formatted;
  }

  _ParsedApiBusMeta _parseRouteInfoColumn(
    String rawRouteInfo, {
    String fallbackUpdatedAt = '',
  }) {
    final trimmed = rawRouteInfo.trim();
    if (trimmed.isEmpty) {
      return _ParsedApiBusMeta(updatedAt: fallbackUpdatedAt);
    }

    if (trimmed.startsWith('{')) {
      try {
        final map = jsonDecode(trimmed) as Map<String, dynamic>;
        final stopsStr = (map['stops'] ?? '').toString();
        final stops = stopsStr
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        final parsedCityTables =
            (map['cityTimetables'] as List<dynamic>? ?? [])
                .whereType<Map>()
                .map(
                  (e) => CityStopTimetable.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .where((e) => e.stopName.isNotEmpty && e.times.isNotEmpty)
                .toList();
        final updatedRaw = (map['updatedAt'] ?? '').toString().trim();
        return _ParsedApiBusMeta(
          routeStops: stops,
          t1Weekday: _parseTimeArray((map['t1Weekday'] ?? '').toString()),
          t1Weekend: _parseTimeArray((map['t1Weekend'] ?? '').toString()),
          t2Weekday: _parseTimeArray((map['t2Weekday'] ?? '').toString()),
          t2Weekend: _parseTimeArray((map['t2Weekend'] ?? '').toString()),
          t1RideLo: (map['t1RideLo'] ?? '').toString().trim(),
          t2RideLo: (map['t2RideLo'] ?? '').toString().trim(),
          company: (map['company'] ?? '').toString().trim(),
          updatedAt: updatedRaw.isNotEmpty ? updatedRaw : fallbackUpdatedAt,
          officialUrl: (map['officialUrl'] as String?)?.trim(),
          officialLabel: (map['officialLabel'] as String?)?.trim(),
          cityTimetables: parsedCityTables,
        );
      } catch (_) {}
    }

    final stops = trimmed
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return _ParsedApiBusMeta(
      routeStops: stops,
      updatedAt: fallbackUpdatedAt,
    );
  }

  String _normalizeRouteKey(String rawBusNo) {
    final m = RegExp(
      r'^([A-Za-z]?\d+(?:-\d+)?[A-Za-z]?)',
    ).firstMatch(rawBusNo.trim());
    final code = (m != null ? m.group(1)! : rawBusNo.trim()).toUpperCase();
    if (code.startsWith('6705')) return '6705A';
    return code.replaceFirst(RegExp(r'^A(?=\d{4})'), '');
  }

  /// 전체 공항버스 목록 조회 (번들 정제 시간표 + 인천공항공사/Supabase 최신 데이터 병합)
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
            for (final s in baseStops) _normalizeRouteKey(s.busNo): s,
          };

          for (final raw in rows) {
            final row = raw as Map<String, dynamic>;
            final rawBusNo = (row['bus_no'] ?? '').toString().trim();
            if (rawBusNo.isEmpty) continue;

            final baseNoMatch = RegExp(
              r'^([A-Za-z]?\d+(?:-\d+)?[A-Za-z]?)',
            ).firstMatch(rawBusNo);
            final normalizedNo = _normalizeRouteKey(rawBusNo);

            final rowUpdatedIso = (row['updated_at'] ?? '').toString();
            final fallbackUpdated = rowUpdatedIso.length >= 10
                ? rowUpdatedIso.substring(0, 10)
                : '';
            final meta = _parseRouteInfoColumn(
              (row['route_info'] ?? '').toString(),
              fallbackUpdatedAt: fallbackUpdated,
            );
            final cityStopNames = meta.cityTimetables
                .map((e) => e.stopName)
                .toList();
            final extraKw = [...meta.routeStops, ...cityStopNames]
                .expand((s) => s.split(RegExp(r'[/\-\s()]+')))
                .where((w) => w.trim().length >= 2)
                .toList();

            if (mergedMap.containsKey(normalizedNo)) {
              final ex = mergedMap[normalizedNo]!;
              final bestCityTimetables =
                  (meta.cityTimetables.isNotEmpty &&
                          meta.cityTimetables.length >=
                              ex.cityStopTimetables.length)
                      ? meta.cityTimetables
                      : ex.cityStopTimetables;
              mergedMap[normalizedNo] = TransportStop(
                id: ex.id,
                region: ex.region,
                stationName: ex.stationName,
                keywords: {...ex.keywords, rawBusNo, ...extraKw}.toList(),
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
                apiRouteStops: meta.routeStops.isNotEmpty
                    ? meta.routeStops
                    : ex.apiRouteStops,
                apiT1WeekdayTimes: meta.t1Weekday.isNotEmpty
                    ? meta.t1Weekday
                    : ex.apiT1WeekdayTimes,
                apiT1WeekendTimes: meta.t1Weekend.isNotEmpty
                    ? meta.t1Weekend
                    : ex.apiT1WeekendTimes,
                apiT2WeekdayTimes: meta.t2Weekday.isNotEmpty
                    ? meta.t2Weekday
                    : ex.apiT2WeekdayTimes,
                apiT2WeekendTimes: meta.t2Weekend.isNotEmpty
                    ? meta.t2Weekend
                    : ex.apiT2WeekendTimes,
                apiT1RideLocation: meta.t1RideLo.isNotEmpty
                    ? meta.t1RideLo
                    : ex.apiT1RideLocation,
                apiT2RideLocation: meta.t2RideLo.isNotEmpty
                    ? meta.t2RideLo
                    : ex.apiT2RideLocation,
                apiCompany: meta.company.isNotEmpty
                    ? meta.company
                    : ex.apiCompany,
                timetableUpdatedAt: meta.updatedAt.isNotEmpty
                    ? meta.updatedAt
                    : ex.timetableUpdatedAt,
                directOfficialUrl: meta.officialUrl ?? ex.directOfficialUrl,
                directOfficialLabel:
                    meta.officialLabel ?? ex.directOfficialLabel,
                cityStopTimetables: bestCityTimetables,
              );
            } else if (!mergedMap.containsKey(rawBusNo.toUpperCase())) {
              final region = (row['region'] ?? '지방').toString();
              final displayNo = baseNoMatch != null
                  ? baseNoMatch.group(1)!
                  : rawBusNo;
              mergedMap[rawBusNo.toUpperCase()] = TransportStop(
                id: 'sb_$rawBusNo',
                region: region,
                stationName:
                    (row['station_name'] ?? '$region 공항버스 ($displayNo)')
                        .toString(),
                keywords: [rawBusNo, displayNo, region, ...extraKw],
                lat: 37.55468,
                lng: 126.97173,
                busNo: displayNo,
                busType: (row['bus_type'] ?? '공항버스').toString(),
                fare: (row['fare'] as int?) ?? 17000,
                firstBus: (row['first_bus'] as String?) ?? '04:30',
                lastBus: (row['last_bus'] as String?) ?? '20:30',
                intervalMin: (row['interval_min'] as int?) ?? 30,
                rideMinT1: 75,
                rideMinT2: 92,
                subwayStation: '서울역 · 공항철도',
                subwayRoute: '인근 전철역 → 공항철도 환승',
                subwayFare: 4750,
                subwayRideMinT1: 70,
                subwayRideMinT2: 78,
                subwayTransfers: 1,
                apiRouteStops: meta.routeStops,
                apiT1WeekdayTimes: meta.t1Weekday,
                apiT1WeekendTimes: meta.t1Weekend,
                apiT2WeekdayTimes: meta.t2Weekday,
                apiT2WeekendTimes: meta.t2Weekend,
                apiT1RideLocation: meta.t1RideLo,
                apiT2RideLocation: meta.t2RideLo,
                apiCompany: meta.company,
                timetableUpdatedAt: meta.updatedAt,
                directOfficialUrl: meta.officialUrl,
                directOfficialLabel: meta.officialLabel,
                cityStopTimetables: meta.cityTimetables,
              );
            }
          }

          _mergedStopsCache = mergedMap.values.toList();
          return _mergedStopsCache!;
        }
      }
    } catch (_) {}

    return baseStops;
  }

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

  Future<FlightSearchResult> searchFlightsByCode({
    required String flightCode,
    required DateTime departureDate,
  }) async {
    final normalized = flightCode.toUpperCase().replaceAll(' ', '');
    if (normalized.isEmpty) {
      return const FlightSearchResult(
        errorMessage: '조회할 항공편명(예: KE703, OZ102)을 입력해 주세요.',
      );
    }

    if (!AppConfig.isSupabaseConfigured) {
      return const FlightSearchResult(
        errorMessage: '항공편 운항 정보를 연결하는 중입니다. 출발 터미널과 시각을 직접 선택해 주세요.',
      );
    }

    try {
      final targetYmd = DateFormat('yyyyMMdd').format(departureDate);
      var rows = await _querySupabaseFlights(
        normalizedCode: normalized,
        scheduleDate: targetYmd,
      );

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
            '인천공항 출발 운항편에서 "$normalized" 편명을 찾지 못했습니다. 편명을 확인하거나 출발 시각을 직접 선택해 주세요.',
      );
    } catch (_) {
      return const FlightSearchResult(
        errorMessage: '네트워크 연결이 불안정합니다. 출발 터미널과 시각을 직접 선택해 주세요.',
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
      } catch (_) {}
    }

    if (terminal == AirportTerminal.t2) {
      final raw = simulateSevere
          ? [
              _buildGateModel('1번 출국장 (동측)', 285),
              _buildGateModel('2번 출국장 (서측)', 220),
            ]
          : [
              _buildGateModel('1번 출국장 (동측)', 115),
              _buildGateModel('2번 출국장 (서측)', 78),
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
