import 'dart:math';

enum AirportTerminal {
  t1('T1', '인천공항 제1여객터미널'),
  t2('T2', '인천공항 제2여객터미널');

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
  subway('지하철+공항철도');

  final String label;
  const TransportMode(this.label);
}

enum ChecklistStage {
  preTrip('pre', 'D-7~D-1 사전준비'),
  departureDay('today', '당일 집 출발 전'),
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
  });

  int busRideMinutesFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 ? rideMinT2 : rideMinT1;

  int subwayRideMinutesFor(AirportTerminal terminal) =>
      terminal == AirportTerminal.t2 ? subwayRideMinT2 : subwayRideMinT1;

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
    bool? isDone,
    String? linkLabel,
    String? linkUrl,
    bool? isHighlightLink,
  }) =>
      ChecklistItem(
        id: id,
        title: title,
        stage: stage,
        tag: tag,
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
  final DateTime activeBoardingTime;
  final DateTime activeAirportArrival;
  final DateTime leaveHomeTime;
  final DateTime startPrepTime;
  final bool isOutsideBusHours;
  final List<ScheduledAlertItem> alerts;

  const ReverseSchedule({
    required this.flightDeparture,
    required this.targetAirportArrival,
    required this.recommendedBusBoarding,
    required this.earlyBusBoarding,
    required this.lateBusBoarding,
    required this.subwayBoarding,
    required this.activeBoardingTime,
    required this.activeAirportArrival,
    required this.leaveHomeTime,
    required this.startPrepTime,
    required this.isOutsideBusHours,
    required this.alerts,
  });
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
  });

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
    );
  }
}
