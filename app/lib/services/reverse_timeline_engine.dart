import 'package:intl/intl.dart';
import '../models/trip_models.dart';

class ReverseTimelineEngine {
  static ReverseSchedule calculate(TripPlan plan) {
    final flight = plan.flight;
    final stop = plan.origin.matchedStop;
    final dep = flight.departureDateTime;
    final targetArrival = dep.subtract(
      Duration(minutes: plan.arrivalBufferMinutes),
    );

    final busRideMin = stop.busRideMinutesFor(flight.terminal);
    final rawLatestBusBoarding = targetArrival.subtract(
      Duration(minutes: busRideMin),
    );

    final firstMinutes = _parseHHMM(stop.firstBus);
    final lastMinutes = _parseHHMM(stop.lastBus);
    final interval = stop.intervalMin <= 0 ? 25 : stop.intervalMin;

    final dayBase = DateTime(
      rawLatestBusBoarding.year,
      rawLatestBusBoarding.month,
      rawLatestBusBoarding.day,
    );
    final firstBusDt = dayBase.add(Duration(minutes: firstMinutes));
    final lastBusDt = dayBase.add(Duration(minutes: lastMinutes));

    bool outsideHours = false;
    DateTime recBus;

    if (rawLatestBusBoarding.isBefore(firstBusDt)) {
      outsideHours = true;
      recBus = firstBusDt;
    } else if (rawLatestBusBoarding.isAfter(lastBusDt)) {
      outsideHours = true;
      recBus = lastBusDt;
    } else {
      final diffMin = rawLatestBusBoarding.difference(firstBusDt).inMinutes;
      final steps = diffMin ~/ interval;
      recBus = firstBusDt.add(Duration(minutes: steps * interval));
    }

    final earlyBus = recBus.subtract(Duration(minutes: interval));
    final lateBus = recBus.add(Duration(minutes: interval));

    final subwayRideMin = stop.subwayRideMinutesFor(flight.terminal);
    final subwayBoarding = targetArrival.subtract(
      Duration(minutes: subwayRideMin),
    );

    final isBus = plan.transportMode == TransportMode.bus;
    final activeBoarding = isBus
        ? (plan.useEarlySafeBus ? earlyBus : recBus)
        : subwayBoarding;
    final activeArrival = activeBoarding.add(
      Duration(minutes: isBus ? busRideMin : subwayRideMin),
    );

    // 캐리어 도보 시간 + 정류장/승강장 대기 여유 5분
    final leaveHome = activeBoarding.subtract(
      Duration(minutes: plan.origin.walkMinutes + 5),
    );

    // 비행기 출발 5시간 전 vs 집 출발 1시간 전 중 현실적인 외출 준비 시작 시각
    final fiveHoursBeforeFlight = dep.subtract(const Duration(hours: 5));
    final oneHourBeforeLeave = leaveHome.subtract(const Duration(hours: 1));
    final startPrep = fiveHoursBeforeFlight.isBefore(leaveHome)
        ? fiveHoursBeforeFlight
        : oneHourBeforeLeave;

    final fmt = DateFormat('HH:mm');
    final transportLabel = isBus
        ? '${stop.busNo}번 공항버스 (${stop.stationName})'
        : '${stop.subwayStation} 지하철·공항철도';

    final d3Date = DateTime(dep.year, dep.month, dep.day)
        .subtract(const Duration(days: 3))
        .add(const Duration(hours: 10));

    final alerts = <ScheduledAlertItem>[
      ScheduledAlertItem(
        id: 101,
        key: 'd3',
        title: '[D-3 출국 준비] 환전·로밍·여권 점검하셨나요?',
        body: '${plan.countryTag} 여행 맞춤 체크리스트에서 사전 준비 항목을 미리 완료해 보세요.',
        scheduledAt: d3Date,
        enabled: plan.alertToggles['d3'] ?? true,
      ),
      ScheduledAlertItem(
        id: 102,
        key: 'checkin24h',
        title: '[온라인 체크인 오픈] ${flight.flightId} 좌석 지정',
        body: '비행기 출발 24시간 전입니다! 항공사 앱/웹에서 온라인 체크인을 진행하세요.',
        scheduledAt: dep.subtract(const Duration(hours: 24)),
        enabled: plan.alertToggles['checkin24h'] ?? true,
      ),
      ScheduledAlertItem(
        id: 103,
        key: 'flight5h',
        title: '[비행기 5시간 전] 준비 시작 & 출국장 혼잡도 확인',
        body: '${fmt.format(leaveHome)}에 집에서 출발해야 합니다. 여권과 보조배터리를 점검하고 인천공항 혼잡도를 확인하세요.',
        scheduledAt: dep.subtract(const Duration(hours: 5)),
        enabled: plan.alertToggles['flight5h'] ?? true,
      ),
      ScheduledAlertItem(
        id: 104,
        key: 'board1h',
        title: '[탑승 1시간 전] ${fmt.format(activeBoarding)} $transportLabel',
        body: '1시간 뒤 탑승 예정입니다. 외출 준비를 마무리하고 짐을 현관 앞에 모아두세요.',
        scheduledAt: activeBoarding.subtract(const Duration(hours: 1)),
        enabled: plan.alertToggles['board1h'] ?? true,
      ),
      ScheduledAlertItem(
        id: 105,
        key: 'leave15m',
        title: '🚨 [15분 뒤 집 출발] 여권 실물 챙기셨나요?',
        body: '${fmt.format(leaveHome)} 현관 출발! 여권 실물, 지갑, 스마트폰, 가스·창문 단속을 마지막으로 체크하세요.',
        scheduledAt: leaveHome.subtract(const Duration(minutes: 15)),
        enabled: plan.alertToggles['leave15m'] ?? true,
      ),
      ScheduledAlertItem(
        id: 106,
        key: 'leaveNow',
        title: '[지금 집에서 출발하세요!] 정류장 도보 ${plan.origin.walkMinutes}분',
        body: '캐리어를 끌고 ${isBus ? stop.stationName : stop.subwayStation}(으)로 이동할 시간입니다.',
        scheduledAt: leaveHome,
        enabled: plan.alertToggles['leaveNow'] ?? true,
      ),
      ScheduledAlertItem(
        id: 107,
        key: 'airportArrive',
        title: '[인천공항 ${flight.terminal.code} 도착] 출국장 & 공항 할 일 확인',
        body: '체크인 카운터(${flight.checkinCounter}) 수속, 환전 수령, 로밍 설정을 잊지 마세요!',
        scheduledAt: activeArrival,
        enabled: plan.alertToggles['airportArrive'] ?? true,
      ),
    ];

    return ReverseSchedule(
      flightDeparture: dep,
      targetAirportArrival: targetArrival,
      recommendedBusBoarding: recBus,
      earlyBusBoarding: earlyBus,
      lateBusBoarding: lateBus,
      subwayBoarding: subwayBoarding,
      activeBoardingTime: activeBoarding,
      activeAirportArrival: activeArrival,
      leaveHomeTime: leaveHome,
      startPrepTime: startPrep,
      isOutsideBusHours: outsideHours,
      alerts: alerts,
    );
  }

  static int _parseHHMM(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return 270;
    final h = int.tryParse(parts[0]) ?? 4;
    final m = int.tryParse(parts[1]) ?? 30;
    return h * 60 + m;
  }
}
