import 'dart:math';

enum AirportTerminal {
  t1('T1', '인천공항 제1터미널'),
  t2('T2', '인천공항 제2터미널');

  final String code;
  final String fullName;
  const AirportTerminal(this.code, this.fullName);

  static AirportTerminal fromCode(String code) {
    final normalized = code.toUpperCase().trim();
    if (normalized.contains('2')) return AirportTerminal.t2;
    return AirportTerminal.t1;
  }
}

enum TransportMode {
  bus('공항버스'),
  subway('지하철 · 공항철도');

  final String label;
  const TransportMode(this.label);
}

enum ChecklistStage {
  preTrip('pre', '출국 전 준비'),
  departureDay('today', '출발 당일'),
  atAirport('airport', '공항 도착 후');

  final String code;
  final String label;
  const ChecklistStage(this.code, this.label);

  static ChecklistStage fromCode(String code) {
    return ChecklistStage.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ChecklistStage.departureDay,
    );
  }
}

/// 운수사 공식 홈페이지에서 파싱된 시내 정류장별 출발 시간표
class CityStopTimetable {
  final String stopName;
  final List<String> times;

  const CityStopTimetable({
    required this.stopName,
    required this.times,
  });

  factory CityStopTimetable.fromJson(Map<String, dynamic> json) {
    final rawStop = (json['stop'] ?? json['stopName'] ?? '').toString().trim();
    final rawTimes = (json['times'] as List<dynamic>? ?? [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return CityStopTimetable(stopName: rawStop, times: rawTimes);
  }

  Map<String, dynamic> toJson() => {
        'stop': stopName,
        'times': times,
      };
}

enum EntryDocType {
  file('file'),
  link('link');

  final String code;
  const EntryDocType(this.code);

  static EntryDocType fromCode(String code) {
    return code == 'link' ? EntryDocType.link : EntryDocType.file;
  }
}

/// 항공기 탑승 단계에 보관하는 사전입국신고서 · 전자비자 항목 (PDF / 이미지 / 웹 링크)
class EntryDeclarationDoc {
  final String id;
  final EntryDocType type;
  final String title;
  final String pathOrUrl;
  final String addedAtIso;

  const EntryDeclarationDoc({
    required this.id,
    required this.type,
    required this.title,
    required this.pathOrUrl,
    required this.addedAtIso,
  });

  bool get isLink => type == EntryDocType.link;
  bool get isPdf => !isLink && pathOrUrl.toLowerCase().endsWith('.pdf');
  bool get isImage => !isLink && !isPdf;

  String get formatBadge {
    if (isLink) return '웹 링크';
    if (isPdf) return 'PDF';
    return 'QR · 이미지';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.code,
        'title': title,
        'pathOrUrl': pathOrUrl,
        'addedAtIso': addedAtIso,
      };

  factory EntryDeclarationDoc.fromJson(Map<String, dynamic> json) =>
      EntryDeclarationDoc(
        id: json['id'] as String? ??
            'doc_${DateTime.now().millisecondsSinceEpoch}',
        type: EntryDocType.fromCode(json['type'] as String? ?? 'file'),
        title: json['title'] as String? ?? '사전입국신고서',
        pathOrUrl: json['pathOrUrl'] as String? ?? '',
        addedAtIso:
            json['addedAtIso'] as String? ?? DateTime.now().toIso8601String(),
      );
}

class FlightInfo {
  final String flightId;
  final String airline;
  final String destination;
  final DateTime departureDateTime;
  final AirportTerminal terminal;
  final String checkinCounter;
  final String gate;
  final String statusNote;

  const FlightInfo({
    required this.flightId,
    required this.airline,
    required this.destination,
    required this.departureDateTime,
    required this.terminal,
    this.checkinCounter = '미정',
    this.gate = '-',
    this.statusNote = '정상운항',
  });

  FlightInfo copyWith({
    String? flightId,
    String? airline,
    String? destination,
    DateTime? departureDateTime,
    AirportTerminal? terminal,
    String? checkinCounter,
    String? gate,
    String? statusNote,
  }) {
    return FlightInfo(
      flightId: flightId ?? this.flightId,
      airline: airline ?? this.airline,
      destination: destination ?? this.destination,
      departureDateTime: departureDateTime ?? this.departureDateTime,
      terminal: terminal ?? this.terminal,
      checkinCounter: checkinCounter ?? this.checkinCounter,
      gate: gate ?? this.gate,
      statusNote: statusNote ?? this.statusNote,
    );
  }

  Map<String, dynamic> toJson() => {
        'flightId': flightId,
        'airline': airline,
        'destination': destination,
        'departureDateTime': departureDateTime.toIso8601String(),
        'terminal': terminal.code,
        'checkinCounter': checkinCounter,
        'gate': gate,
        'statusNote': statusNote,
      };

  factory FlightInfo.fromJson(Map<String, dynamic> json) => FlightInfo(
        flightId: json['flightId'] as String? ?? '직접입력',
        airline: json['airline'] as String? ?? '항공사',
        destination: json['destination'] as String? ?? '해외출국',
        departureDateTime: DateTime.parse(json['departureDateTime'] as String),
        terminal: AirportTerminal.fromCode(json['terminal'] as String? ?? 'T1'),
        checkinCounter: json['checkinCounter'] as String? ?? '미정',
        gate: json['gate'] as String? ?? '-',
        statusNote: json['statusNote'] as String? ?? '정상운항',
      );
}

class TransportStop {
  final String id;
  final String region;
  final String stationName;
  final List<String> keywords;
  final double lat;
  final double lng;
  final String busNo;
  final String busType;
  final int fare;
  final String firstBus;
  final String lastBus;
  final int intervalMin;
  final int rideMinT1;
  final int rideMinT2;
  final String subwayStation;
  final String subwayRoute;
  final int subwayFare;
  final int subwayRideMinT1;
  final int subwayRideMinT2;
  final int subwayTransfers;

  // 인천국제공항공사 BusInformation API + 공식 홈페이지 파싱 메타데이터
  final List<String> apiRouteStops;
  final List<String> apiT1WeekdayTimes;
  final List<String> apiT1WeekendTimes;
  final List<String> apiT2WeekdayTimes;
  final List<String> apiT2WeekendTimes;
  final String apiT1RideLocation;
  final String apiT2RideLocation;
  final String apiCompany;
  final String timetableUpdatedAt;
  final String? directOfficialUrl;
  final String? directOfficialLabel;
  final List<CityStopTimetable> cityStopTimetables;

  const TransportStop({
    required this.id,
    required this.region,
    required this.stationName,
    required this.keywords,
    required this.lat,
    required this.lng,
    required this.busNo,
    required this.busType,
    required this.fare,
    required this.firstBus,
    required this.lastBus,
    required this.intervalMin,
    required this.rideMinT1,
    required this.rideMinT2,
    required this.subwayStation,
    required this.subwayRoute,
    required this.subwayFare,
    required this.subwayRideMinT1,
    required this.subwayRideMinT2,
    required this.subwayTransfers,
    this.apiRouteStops = const [],
    this.apiT1WeekdayTimes = const [],
    this.apiT1WeekendTimes = const [],
    this.apiT2WeekdayTimes = const [],
    this.apiT2WeekendTimes = const [],
    this.apiT1RideLocation = '',
    this.apiT2RideLocation = '',
    this.apiCompany = '',
    this.timetableUpdatedAt = '',
    this.directOfficialUrl,
    this.directOfficialLabel,
    this.cityStopTimetables = const [],
  });

  int busRideMinutesFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 ? rideMinT2 : rideMinT1;

  int subwayRideMinutesFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 ? subwayRideMinT2 : subwayRideMinT1;

  List<String> apiWeekdayTimesFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 && apiT2WeekdayTimes.isNotEmpty
          ? apiT2WeekdayTimes
          : apiT1WeekdayTimes;

  List<String> apiWeekendTimesFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 && apiT2WeekendTimes.isNotEmpty
          ? apiT2WeekendTimes
          : apiT1WeekendTimes;

  String apiRideLocationFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 ? apiT2RideLocation : apiT1RideLocation;

  /// 서로 다른 데이터 소스 간 정거장 이름 일치 여부 퍼지 판별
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

  /// 시간표 업데이트 기준일 표시용 (예: 2026.12.29)
  String get formattedUpdatedAt {
    final raw = timetableUpdatedAt.trim();
    if (raw.length >= 10) {
      return raw.substring(0, 10).replaceAll('-', '.');
    }
    return '2026.12.29';
  }

  static const Map<String, String> _airportLimoCatMap = {
    '6001': '1',
    '6002': '2',
    '6003': '74',
    '6004': '10',
    '6005': '13',
    '6007': '14',
    '6008': '65',
    '6010': '16',
    '6011': '17',
    '6012': '18',
    '6013': '19',
    '6014': '20',
    '6015': '21',
    '6016': '22',
    '6017': '77',
    '6018': '66',
    '6019': '25',
    'N6000': '26',
    'N6002': '80',
  };

  static const Map<String, String> _caltPageMap = {
    '6100': '01.php',
    '6100-1': '01-1.php',
    '6101': '02.php',
    '6102': '03.php',
    '6103': '04.php',
    '6104': '07.php',
  };

  String get _normalizedShortNo {
    final m = RegExp(r'^([A-Za-z]?\d+(?:-\d+)?[A-Za-z]?)').firstMatch(busNo);
    final raw = (m != null ? m.group(1)! : busNo).toUpperCase();
    // 번들 JSON의 A4100 -> 4100 정규화
    return raw.replaceFirst(RegExp(r'^A(?=\d{4})'), '');
  }

  /// 해당 버스 노선 번호 페이지로 바로 연결되는 운수사 공식/직결 URL
  String get officialCityTimetableUrl {
    if (directOfficialUrl != null && directOfficialUrl!.trim().isNotEmpty) {
      return directOfficialUrl!.trim();
    }
    final no = _normalizedShortNo;
    if (_airportLimoCatMap.containsKey(no)) {
      return 'https://www.airportlimousine.co.kr/sub/sub01.php?cat_no=${_airportLimoCatMap[no]}';
    }
    if (no == 'N6001' || no == '6030') {
      return 'https://www.airportlimousine.co.kr/sub/sub01.php?cat_no=26';
    }
    if (const {
      '6006',
      '6009',
      '6020',
      '6200',
      '6300',
      '6500',
      '6600',
    }.contains(no)) {
      return 'https://www.seoulairbus.com/ko/bus/$no';
    }
    if (const {
          '6701',
          '6702',
          '6703',
          '6705A',
          'N6701',
          'N6703',
        }.contains(no) ||
        no.startsWith('6705')) {
      final target = no.startsWith('6705') ? '6705A' : no;
      return 'https://www.klimousine.com/bus/limousine.php?bus_no=$target#inner';
    }
    if (_caltPageMap.containsKey(no)) {
      return 'https://www.calt.co.kr/limousine/${_caltPageMap[no]}';
    }
    if (RegExp(r'^N?4[0124]00(-\d)?$').hasMatch(no) ||
        apiCompany.contains('경기공항리무진')) {
      return 'http://ggairportbus.co.kr/timetable/incheon-time/';
    }
    if (no == '6770') {
      return 'https://www.letskorail.com/ebizprd/EbizPrdPassKtxAirportView.do';
    }
    if (RegExp(r'^[A-Z]?\d+').hasMatch(no)) {
      return 'https://m.map.kakao.com/actions/searchView?q=${Uri.encodeComponent('공항버스 $no')}';
    }
    return 'https://m.search.naver.com/search.naver?query=${Uri.encodeComponent('인천공항버스 $busNo 시간표')}';
  }

  String get officialCityTimetableLabel {
    if (directOfficialLabel != null &&
        directOfficialLabel!.trim().isNotEmpty) {
      return directOfficialLabel!.trim();
    }
    final no = _normalizedShortNo;
    if (_airportLimoCatMap.containsKey(no) ||
        no == 'N6001' ||
        no == '6030') {
      return '공항리무진 $busNo번 공식 시간표';
    }
    if (const {
      '6006',
      '6009',
      '6020',
      '6200',
      '6300',
      '6500',
      '6600',
    }.contains(no)) {
      return '서울공항리무진 $no번 공식 시간표';
    }
    if (const {
          '6701',
          '6702',
          '6703',
          '6705A',
          'N6701',
          'N6703',
        }.contains(no) ||
        no.startsWith('6705')) {
      return 'K리무진 $busNo번 공식 시간표';
    }
    if (_caltPageMap.containsKey(no)) {
      return '한국도심공항 $busNo번 공식 시간표';
    }
    if (RegExp(r'^N?4[012]00(-\d)?$').hasMatch(no) ||
        apiCompany.contains('경기공항리무진')) {
      return '경기공항리무진 $busNo번 공식 시간표';
    }
    if (no == '6770') {
      return '코레일 6770번 공식 시간표';
    }
    return '$busNo 노선 최신 운행·시간표 확인';
  }

  double distanceMetersFrom(double fromLat, double fromLng) {
    const earthRadius = 6371000.0;
    final dLat = _deg2rad(lat - fromLat);
    final dLng = _deg2rad(lng - fromLng);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_deg2rad(fromLat)) *
            cos(_deg2rad(lat)) *
            sin(dLng / 2) *
            sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  int estimateSuitcaseWalkMinutes(double fromLat, double fromLng) {
    final dist = distanceMetersFrom(fromLat, fromLng);
    final walkMeters = dist * 1.3;
    final mins = (walkMeters / 60.0).round();
    return mins.clamp(4, 30);
  }

  static double _deg2rad(double deg) => deg * (pi / 180.0);

  factory TransportStop.fromJson(Map<String, dynamic> json) => TransportStop(
        id: json['id'] as String,
        region: json['region'] as String,
        stationName: json['stationName'] as String,
        keywords: (json['keywords'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        busNo: json['busNo'] as String,
        busType: json['busType'] as String,
        fare: json['fare'] as int,
        firstBus: json['firstBus'] as String,
        lastBus: json['lastBus'] as String,
        intervalMin: json['intervalMin'] as int,
        rideMinT1: json['rideMinT1'] as int,
        rideMinT2: json['rideMinT2'] as int,
        subwayStation: json['subwayStation'] as String,
        subwayRoute: json['subwayRoute'] as String,
        subwayFare: json['subwayFare'] as int,
        subwayRideMinT1: json['subwayRideMinT1'] as int,
        subwayRideMinT2: json['subwayRideMinT2'] as int,
        subwayTransfers: json['subwayTransfers'] as int,
        apiRouteStops: (json['apiRouteStops'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        apiT1WeekdayTimes: (json['apiT1WeekdayTimes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        apiT1WeekendTimes: (json['apiT1WeekendTimes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        apiT2WeekdayTimes: (json['apiT2WeekdayTimes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        apiT2WeekendTimes: (json['apiT2WeekendTimes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        apiT1RideLocation: json['apiT1RideLocation'] as String? ?? '',
        apiT2RideLocation: json['apiT2RideLocation'] as String? ?? '',
        apiCompany: json['apiCompany'] as String? ?? '',
        timetableUpdatedAt: json['timetableUpdatedAt'] as String? ?? '',
        directOfficialUrl: json['directOfficialUrl'] as String?,
        directOfficialLabel: json['directOfficialLabel'] as String?,
        cityStopTimetables:
            (json['cityStopTimetables'] as List<dynamic>? ?? [])
                .whereType<Map>()
                .map(
                  (e) => CityStopTimetable.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'region': region,
        'stationName': stationName,
        'keywords': keywords,
        'lat': lat,
        'lng': lng,
        'busNo': busNo,
        'busType': busType,
        'fare': fare,
        'firstBus': firstBus,
        'lastBus': lastBus,
        'intervalMin': intervalMin,
        'rideMinT1': rideMinT1,
        'rideMinT2': rideMinT2,
        'subwayStation': subwayStation,
        'subwayRoute': subwayRoute,
        'subwayFare': subwayFare,
        'subwayRideMinT1': subwayRideMinT1,
        'subwayRideMinT2': subwayRideMinT2,
        'subwayTransfers': subwayTransfers,
        'apiRouteStops': apiRouteStops,
        'apiT1WeekdayTimes': apiT1WeekdayTimes,
        'apiT1WeekendTimes': apiT1WeekendTimes,
        'apiT2WeekdayTimes': apiT2WeekdayTimes,
        'apiT2WeekendTimes': apiT2WeekendTimes,
        'apiT1RideLocation': apiT1RideLocation,
        'apiT2RideLocation': apiT2RideLocation,
        'apiCompany': apiCompany,
        'timetableUpdatedAt': timetableUpdatedAt,
        'directOfficialUrl': directOfficialUrl,
        'directOfficialLabel': directOfficialLabel,
        'cityStopTimetables':
            cityStopTimetables.map((e) => e.toJson()).toList(),
      };
}

class OriginLocation {
  final String addressName;
  final double lat;
  final double lng;
  final TransportStop matchedStop;
  final int walkMinutes;

  const OriginLocation({
    required this.addressName,
    required this.lat,
    required this.lng,
    required this.matchedStop,
    required this.walkMinutes,
  });

  OriginLocation copyWith({
    String? addressName,
    double? lat,
    double? lng,
    TransportStop? matchedStop,
    int? walkMinutes,
  }) {
    return OriginLocation(
      addressName: addressName ?? this.addressName,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      matchedStop: matchedStop ?? this.matchedStop,
      walkMinutes: walkMinutes ?? this.walkMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
        'addressName': addressName,
        'lat': lat,
        'lng': lng,
        'matchedStop': matchedStop.toJson(),
        'walkMinutes': walkMinutes,
      };

  factory OriginLocation.fromJson(Map<String, dynamic> json) => OriginLocation(
        addressName: json['addressName'] as String,
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        matchedStop: TransportStop.fromJson(
          json['matchedStop'] as Map<String, dynamic>,
        ),
        walkMinutes: json['walkMinutes'] as int? ?? 7,
      );
}

class ChecklistItem {
  final String id;
  final String title;
  final ChecklistStage stage;
  final String tag;
  final bool isUrgent;
  final bool isCustom;
  final bool isDone;
  final String? linkLabel;
  final String? linkUrl;
  final bool isHighlightLink;

  const ChecklistItem({
    required this.id,
    required this.title,
    required this.stage,
    required this.tag,
    this.isUrgent = false,
    this.isCustom = false,
    this.isDone = false,
    this.linkLabel,
    this.linkUrl,
    this.isHighlightLink = false,
  });

  bool get hasLink => linkUrl != null && linkUrl!.trim().isNotEmpty;

  ChecklistItem copyWith({
    ChecklistStage? stage,
    String? tag,
    bool? isDone,
    String? linkLabel,
    String? linkUrl,
    bool? isHighlightLink,
  }) =>
      ChecklistItem(
        id: id,
        title: title,
        stage: stage ?? this.stage,
        tag: tag ?? this.tag,
        isUrgent: isUrgent,
        isCustom: isCustom,
        isDone: isDone ?? this.isDone,
        linkLabel: linkLabel ?? this.linkLabel,
        linkUrl: linkUrl ?? this.linkUrl,
        isHighlightLink: isHighlightLink ?? this.isHighlightLink,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'stage': stage.code,
        'tag': tag,
        'isUrgent': isUrgent,
        'isCustom': isCustom,
        'isDone': isDone,
        'linkLabel': linkLabel,
        'linkUrl': linkUrl,
        'isHighlightLink': isHighlightLink,
      };

  factory ChecklistItem.fromJson(Map<String, dynamic> json) => ChecklistItem(
        id: json['id'] as String,
        title: json['title'] as String,
        stage: ChecklistStage.fromCode(json['stage'] as String? ?? 'today'),
        tag: json['tag'] as String? ?? '준비물',
        isUrgent: json['isUrgent'] as bool? ?? false,
        isCustom: json['isCustom'] as bool? ?? false,
        isDone: json['isDone'] as bool? ?? false,
        linkLabel: json['linkLabel'] as String?,
        linkUrl: json['linkUrl'] as String?,
        isHighlightLink: json['isHighlightLink'] as bool? ?? false,
      );
}

class ScheduledAlertItem {
  final int id;
  final String key;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final bool enabled;

  const ScheduledAlertItem({
    required this.id,
    required this.key,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.enabled,
  });
}

class ReverseSchedule {
  final DateTime flightDeparture;
  final DateTime targetAirportArrival;
  final DateTime recommendedBusBoarding;
  final DateTime earlyBusBoarding;
  final DateTime lateBusBoarding;
  final DateTime subwayBoarding;
  final DateTime earlySubwayBoarding;
  final DateTime activeBoardingTime;
  final DateTime activeAirportArrival;
  final DateTime leaveHomeTime;
  final DateTime startPrepTime;
  final bool isOutsideBusHours;
  final bool isOutsideSubwayHours;
  final bool isCustomBusTimeActive;
  final bool isCustomSubwayTimeActive;
  final bool isOfficialTimetableApplied;
  final bool isSubwayTimetableApplied;
  final String? matchedOfficialStopName;
  final int effectiveBusRideMinutes;
  final int effectiveSubwayRideMinutes;
  final String effectiveSubwayStationName;
  final String effectiveSubwayRouteSummary;
  final String effectiveSubwayBreakdownSummary;
  final int effectiveSubwayFare;
  final int effectiveSubwayTransferCount;
  final List<ScheduledAlertItem> alerts;

  const ReverseSchedule({
    required this.flightDeparture,
    required this.targetAirportArrival,
    required this.recommendedBusBoarding,
    required this.earlyBusBoarding,
    required this.lateBusBoarding,
    required this.subwayBoarding,
    DateTime? earlySubwayBoarding,
    required this.activeBoardingTime,
    required this.activeAirportArrival,
    required this.leaveHomeTime,
    required this.startPrepTime,
    required this.isOutsideBusHours,
    this.isOutsideSubwayHours = false,
    this.isCustomBusTimeActive = false,
    this.isCustomSubwayTimeActive = false,
    this.isOfficialTimetableApplied = false,
    this.isSubwayTimetableApplied = false,
    this.matchedOfficialStopName,
    this.effectiveBusRideMinutes = 65,
    this.effectiveSubwayRideMinutes = 60,
    this.effectiveSubwayStationName = '서울역',
    this.effectiveSubwayRouteSummary = '공항철도 직결',
    this.effectiveSubwayBreakdownSummary = '',
    this.effectiveSubwayFare = 4450,
    this.effectiveSubwayTransferCount = 0,
    required this.alerts,
  }) : earlySubwayBoarding = earlySubwayBoarding ?? subwayBoarding;
}

class GateCongestion {
  final String gateName;
  final int waitCount;
  final int estimatedWaitMinutes;
  final String level;
  final bool isBestChoice;

  const GateCongestion({
    required this.gateName,
    required this.waitCount,
    required this.estimatedWaitMinutes,
    required this.level,
    this.isBestChoice = false,
  });

  bool get isSevere => level.contains('혼잡');
}

class TripPlan {
  final FlightInfo flight;
  final OriginLocation origin;
  final int arrivalBufferMinutes;
  final TransportMode transportMode;
  final bool useEarlySafeBus;
  final String countryTag;
  final String companionTag;
  final List<ChecklistItem> checklist;
  final Map<String, bool> alertToggles;
  final bool ongoingBannerEnabled;

  // 사용자 입력 집 위치 및 선택 탑승 정류장 · 직접 수정 버스 시각
  final String homeAddress;
  final bool busTimeConfirmed;
  final String? customBusBoardingHm;
  final String? selectedBoardingStopName;
  final int? customBusRideMinutes;

  // 지하철 · 공항철도 출발역 및 직접 수정 전철 시각 · 직통열차 옵션
  final String? selectedSubwayStationName;
  final bool useArexExpress;
  final String? customSubwayBoardingHm;
  final int? customSubwayRideMinutes;

  // 항공기 탑승 단계: 모바일 탑승권 이미지 & 사전입국신고서(PDF/이미지/링크) 보관함
  final String? boardingPassImagePath;
  final List<EntryDeclarationDoc> entryDocuments;

  const TripPlan({
    required this.flight,
    required this.origin,
    this.arrivalBufferMinutes = 180,
    this.transportMode = TransportMode.bus,
    this.useEarlySafeBus = false,
    this.countryTag = '일본',
    this.companionTag = '혼자',
    required this.checklist,
    required this.alertToggles,
    this.ongoingBannerEnabled = true,
    this.homeAddress = '',
    this.busTimeConfirmed = true,
    this.customBusBoardingHm,
    this.selectedBoardingStopName,
    this.customBusRideMinutes,
    this.selectedSubwayStationName,
    this.useArexExpress = false,
    this.customSubwayBoardingHm,
    this.customSubwayRideMinutes,
    this.boardingPassImagePath,
    this.entryDocuments = const [],
  });

  String get effectiveSubwayStation {
    final s = selectedSubwayStationName?.trim();
    if (s != null && s.isNotEmpty) {
      return s.endsWith('역') ? s : '$s역';
    }
    return origin.matchedStop.subwayStation;
  }

  TripPlan copyWith({
    FlightInfo? flight,
    OriginLocation? origin,
    int? arrivalBufferMinutes,
    TransportMode? transportMode,
    bool? useEarlySafeBus,
    String? countryTag,
    String? companionTag,
    List<ChecklistItem>? checklist,
    Map<String, bool>? alertToggles,
    bool? ongoingBannerEnabled,
    String? homeAddress,
    bool? busTimeConfirmed,
    String? customBusBoardingHm,
    bool clearCustomBusBoarding = false,
    String? selectedBoardingStopName,
    bool clearSelectedBoardingStop = false,
    int? customBusRideMinutes,
    bool clearCustomBusRideMinutes = false,
    String? selectedSubwayStationName,
    bool clearSelectedSubwayStation = false,
    bool? useArexExpress,
    String? customSubwayBoardingHm,
    bool clearCustomSubwayBoarding = false,
    int? customSubwayRideMinutes,
    bool clearCustomSubwayRideMinutes = false,
    String? boardingPassImagePath,
    bool clearBoardingPassImage = false,
    List<EntryDeclarationDoc>? entryDocuments,
  }) {
    return TripPlan(
      flight: flight ?? this.flight,
      origin: origin ?? this.origin,
      arrivalBufferMinutes: arrivalBufferMinutes ?? this.arrivalBufferMinutes,
      transportMode: transportMode ?? this.transportMode,
      useEarlySafeBus: useEarlySafeBus ?? this.useEarlySafeBus,
      countryTag: countryTag ?? this.countryTag,
      companionTag: companionTag ?? this.companionTag,
      checklist: checklist ?? this.checklist,
      alertToggles: alertToggles ?? this.alertToggles,
      ongoingBannerEnabled: ongoingBannerEnabled ?? this.ongoingBannerEnabled,
      homeAddress: homeAddress ?? this.homeAddress,
      busTimeConfirmed: busTimeConfirmed ?? this.busTimeConfirmed,
      customBusBoardingHm: clearCustomBusBoarding
          ? null
          : (customBusBoardingHm ?? this.customBusBoardingHm),
      selectedBoardingStopName: clearSelectedBoardingStop
          ? null
          : (selectedBoardingStopName ?? this.selectedBoardingStopName),
      customBusRideMinutes: clearCustomBusRideMinutes
          ? null
          : (customBusRideMinutes ?? this.customBusRideMinutes),
      selectedSubwayStationName: clearSelectedSubwayStation
          ? null
          : (selectedSubwayStationName ?? this.selectedSubwayStationName),
      useArexExpress: useArexExpress ?? this.useArexExpress,
      customSubwayBoardingHm: clearCustomSubwayBoarding
          ? null
          : (customSubwayBoardingHm ?? this.customSubwayBoardingHm),
      customSubwayRideMinutes: clearCustomSubwayRideMinutes
          ? null
          : (customSubwayRideMinutes ?? this.customSubwayRideMinutes),
      boardingPassImagePath: clearBoardingPassImage
          ? null
          : (boardingPassImagePath ?? this.boardingPassImagePath),
      entryDocuments: entryDocuments ?? this.entryDocuments,
    );
  }

  Map<String, dynamic> toJson() => {
        'flight': flight.toJson(),
        'origin': origin.toJson(),
        'arrivalBufferMinutes': arrivalBufferMinutes,
        'transportMode': transportMode.name,
        'useEarlySafeBus': useEarlySafeBus,
        'countryTag': countryTag,
        'companionTag': companionTag,
        'checklist': checklist.map((e) => e.toJson()).toList(),
        'alertToggles': alertToggles,
        'ongoingBannerEnabled': ongoingBannerEnabled,
        'homeAddress': homeAddress,
        'busTimeConfirmed': busTimeConfirmed,
        'customBusBoardingHm': customBusBoardingHm,
        'selectedBoardingStopName': selectedBoardingStopName,
        'customBusRideMinutes': customBusRideMinutes,
        'selectedSubwayStationName': selectedSubwayStationName,
        'useArexExpress': useArexExpress,
        'customSubwayBoardingHm': customSubwayBoardingHm,
        'customSubwayRideMinutes': customSubwayRideMinutes,
        'boardingPassImagePath': boardingPassImagePath,
        'entryDocuments': entryDocuments.map((e) => e.toJson()).toList(),
      };

  factory TripPlan.fromJson(Map<String, dynamic> json) {
    final modeName = json['transportMode'] as String? ?? 'bus';
    final mode = TransportMode.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => TransportMode.bus,
    );
    final rawToggles = json['alertToggles'] as Map<String, dynamic>? ?? {};
    return TripPlan(
      flight: FlightInfo.fromJson(json['flight'] as Map<String, dynamic>),
      origin: OriginLocation.fromJson(json['origin'] as Map<String, dynamic>),
      arrivalBufferMinutes: json['arrivalBufferMinutes'] as int? ?? 180,
      transportMode: mode,
      useEarlySafeBus: json['useEarlySafeBus'] as bool? ?? false,
      countryTag: json['countryTag'] as String? ?? '일본',
      companionTag: json['companionTag'] as String? ?? '혼자',
      checklist: (json['checklist'] as List<dynamic>? ?? [])
          .map((e) => ChecklistItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      alertToggles: rawToggles.map((k, v) => MapEntry(k, v == true)),
      ongoingBannerEnabled: json['ongoingBannerEnabled'] as bool? ?? true,
      homeAddress: json['homeAddress'] as String? ?? '',
      busTimeConfirmed: json['busTimeConfirmed'] as bool? ?? true,
      customBusBoardingHm: json['customBusBoardingHm'] as String?,
      selectedBoardingStopName: json['selectedBoardingStopName'] as String?,
      customBusRideMinutes: json['customBusRideMinutes'] as int?,
      selectedSubwayStationName: json['selectedSubwayStationName'] as String?,
      useArexExpress: json['useArexExpress'] as bool? ?? false,
      customSubwayBoardingHm: json['customSubwayBoardingHm'] as String?,
      customSubwayRideMinutes: json['customSubwayRideMinutes'] as int?,
      boardingPassImagePath: json['boardingPassImagePath'] as String?,
      entryDocuments: (json['entryDocuments'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(
            (e) => EntryDeclarationDoc.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(),
    );
  }
}
