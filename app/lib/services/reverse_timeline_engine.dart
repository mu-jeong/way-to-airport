import 'package:intl/intl.dart';
import '../models/trip_models.dart';
import 'airline_checkin_service.dart';
import 'subway_route_service.dart';

class ReverseTimelineEngine {
  /// 배차간격으로 가상의 버스 도착 시각을 유추하지 않고,
  /// 목표 공항 도착 시각으로부터 실제 이동 소요시간을 역산하거나 사용자가 확인·지정한 버스 시각을 반영합니다.
  static ReverseSchedule calculate(TripPlan plan) {
    final flight = plan.flight;
    final stop = plan.origin.matchedStop;
    final dep = flight.departureDateTime;
    final targetArrival = dep.subtract(
      Duration(minutes: plan.arrivalBufferMinutes),
    );

    final busRideMin =
        plan.customBusRideMinutes ?? stop.busRideMinutesFor(flight.terminal);
    // 목표 공항 도착 시각에 늦지 않기 위한 권장 탑승 마지노선 시각
    final cutoffBus = targetArrival.subtract(Duration(minutes: busRideMin));

    // 운수사 공식 홈페이지에서 파싱된 정류장별 시간표가 있으면 해당 시간표를 기본값으로 활용
    final matchedStopTable = _matchCityStopTable(
      stop.cityStopTimetables,
      preferredStopName: plan.selectedBoardingStopName,
      homeAddress: plan.homeAddress,
    );

    DateTime recBus = cutoffBus;
    DateTime earlyBus = cutoffBus.subtract(
      Duration(minutes: stop.intervalMin.clamp(20, 45)),
    );
    DateTime lateBus = cutoffBus.add(
      Duration(minutes: stop.intervalMin.clamp(20, 45)),
    );
    bool officialApplied = false;

    if (matchedStopTable != null && matchedStopTable.times.isNotEmpty) {
      final candidateSlots = <DateTime>[];
      for (final baseOffset in const [-1, 0]) {
        final day = DateTime(
          cutoffBus.year,
          cutoffBus.month,
          cutoffBus.day,
        ).add(Duration(days: baseOffset));
        for (final hmStr in matchedStopTable.times) {
          candidateSlots.add(day.add(Duration(minutes: _parseHHMM(hmStr))));
        }
      }
      candidateSlots.sort();

      int bestIdx = -1;
      for (int i = 0; i < candidateSlots.length; i++) {
        if (!candidateSlots[i].isAfter(cutoffBus)) {
          bestIdx = i;
        }
      }
      if (bestIdx >= 0 &&
          cutoffBus.difference(candidateSlots[bestIdx]).inMinutes <= 150) {
        recBus = candidateSlots[bestIdx];
        earlyBus = bestIdx > 0
            ? candidateSlots[bestIdx - 1]
            : recBus.subtract(Duration(minutes: stop.intervalMin.clamp(15, 40)));
        lateBus = bestIdx + 1 < candidateSlots.length
            ? candidateSlots[bestIdx + 1]
            : recBus.add(Duration(minutes: stop.intervalMin.clamp(15, 40)));
        officialApplied = true;
      }
    }

    // 첫차~막차 운행 시간 범위 체크 (API 실제 첫·막차 기준)
    final firstMinutes = _parseHHMM(stop.firstBus);
    final lastMinutes = _parseHHMM(stop.lastBus);

    // 지하철 · 공항철도 역간 다익스트라 최단시간 + 역별 차등 환승시간 + DB 주간 시간표 매칭
    final requestedSubwayStation = plan.effectiveSubwayStation;
    final subwayEst = SubwayRouteService.instance.estimateRoute(
      departureStation: requestedSubwayStation,
      terminal: flight.terminal,
      useArexExpress: plan.useArexExpress,
      targetArrivalTime: targetArrival,
    );

    final subwayRideMin =
        plan.customSubwayRideMinutes ??
        subwayEst?.totalMinutes ??
        stop.subwayRideMinutesFor(flight.terminal);
    final cutoffSubway = targetArrival.subtract(
      Duration(minutes: subwayRideMin),
    );

    DateTime recSubway = cutoffSubway;
    DateTime earlySubway = cutoffSubway.subtract(const Duration(minutes: 15));
    bool subwayTimetableApplied = false;

    final depSubwayTable = subwayEst?.departureTimetable;
    if (depSubwayTable != null) {
      final times = depSubwayTable.timesForDate(cutoffSubway);
      if (times.isNotEmpty) {
        final subCandidates = <DateTime>[];
        for (final baseOffset in const [-1, 0]) {
          final day = DateTime(
            cutoffSubway.year,
            cutoffSubway.month,
            cutoffSubway.day,
          ).add(Duration(days: baseOffset));
          for (final hmStr in times) {
            subCandidates.add(day.add(Duration(minutes: _parseHHMM(hmStr))));
          }
        }
        subCandidates.sort();

        int subBestIdx = -1;
        for (int i = 0; i < subCandidates.length; i++) {
          if (!subCandidates[i].isAfter(cutoffSubway)) {
            subBestIdx = i;
          }
        }
        if (subBestIdx >= 0 &&
            cutoffSubway.difference(subCandidates[subBestIdx]).inMinutes <=
                120) {
          recSubway = subCandidates[subBestIdx];
          final stepBack = depSubwayTable.isExpress &&
                  depSubwayTable.lineName.contains('공항')
              ? 1
              : 2;
          earlySubway = subBestIdx >= stepBack
              ? subCandidates[subBestIdx - stepBack]
              : (subBestIdx >= 1
                    ? subCandidates[subBestIdx - 1]
                    : recSubway.subtract(const Duration(minutes: 15)));
          subwayTimetableApplied = true;
        }
      }
    }

    final isBus = plan.transportMode == TransportMode.bus;

    DateTime? customBoardingDt;
    if (isBus &&
        plan.customBusBoardingHm != null &&
        plan.customBusBoardingHm!.trim().isNotEmpty) {
      final mins = _parseHHMM(plan.customBusBoardingHm!);
      var candidate = DateTime(dep.year, dep.month, dep.day).add(
        Duration(minutes: mins),
      );
      if (candidate.isAfter(dep)) {
        candidate = candidate.subtract(const Duration(days: 1));
      }
      customBoardingDt = candidate;
    }

    DateTime? customSubwayDt;
    if (!isBus &&
        plan.customSubwayBoardingHm != null &&
        plan.customSubwayBoardingHm!.trim().isNotEmpty) {
      final mins = _parseHHMM(plan.customSubwayBoardingHm!);
      var candidate = DateTime(dep.year, dep.month, dep.day).add(
        Duration(minutes: mins),
      );
      if (candidate.isAfter(dep)) {
        candidate = candidate.subtract(const Duration(days: 1));
      }
      customSubwayDt = candidate;
    }

    final activeBoarding = isBus
        ? (customBoardingDt ?? (plan.useEarlySafeBus ? earlyBus : recBus))
        : (customSubwayDt ??
              (plan.useEarlySafeBus ? earlySubway : recSubway));

    final checkBusDt = customBoardingDt ?? recBus;
    final dayBase = DateTime(checkBusDt.year, checkBusDt.month, checkBusDt.day);
    final firstBusDt = dayBase.add(Duration(minutes: firstMinutes));
    var lastBusDt = dayBase.add(Duration(minutes: lastMinutes));
    if (lastBusDt.isBefore(firstBusDt)) {
      lastBusDt = lastBusDt.add(const Duration(days: 1));
    }
    final outsideHours =
        checkBusDt.isBefore(firstBusDt) || checkBusDt.isAfter(lastBusDt);

    final subFirstMin = _parseHHMM(subwayEst?.firstTrainHm ?? '05:20');
    final subLastMin = _parseHHMM(subwayEst?.lastTrainHm ?? '23:45');
    final checkSubDt = customSubwayDt ?? recSubway;
    final subDayBase = DateTime(
      checkSubDt.year,
      checkSubDt.month,
      checkSubDt.day,
    );
    final firstSubDt = subDayBase.add(Duration(minutes: subFirstMin));
    var lastSubDt = subDayBase.add(Duration(minutes: subLastMin));
    if (lastSubDt.isBefore(firstSubDt)) {
      lastSubDt = lastSubDt.add(const Duration(days: 1));
    }
    final outsideSubwayHours =
        checkSubDt.isBefore(firstSubDt) || checkSubDt.isAfter(lastSubDt);

    final activeArrival = activeBoarding.add(
      Duration(minutes: isBus ? busRideMin : subwayRideMin),
    );

    // 캐리어 도보 시간 + 정류장 대기 여유 5분
    final leaveHome = activeBoarding.subtract(
      Duration(minutes: plan.origin.walkMinutes + 5),
    );

    final fiveHoursBeforeFlight = dep.subtract(const Duration(hours: 5));
    final oneHourBeforeLeave = leaveHome.subtract(const Duration(hours: 1));
    final startPrep = fiveHoursBeforeFlight.isBefore(leaveHome)
        ? fiveHoursBeforeFlight
        : oneHourBeforeLeave;

    final fmt = DateFormat('HH:mm');
    final effectiveSubwayStation =
        subwayEst?.departureDisplay ?? requestedSubwayStation;
    final effectiveSubwayRoute =
        subwayEst?.routeSummary ?? stop.subwayRoute;
    final effectiveSubwayBreakdown =
        subwayEst?.breakdownSummary ??
        '약 $subwayRideMin분 소요 · 환승 ${stop.subwayTransfers}회';
    final effectiveSubwayFare = subwayEst?.estimatedFare ?? stop.subwayFare;
    final effectiveSubwayTransfers =
        subwayEst?.transferCount ?? stop.subwayTransfers;

    final transportLabel = isBus
        ? '${stop.busNo}번 공항버스'
        : '$effectiveSubwayStation 지하철 · 공항철도';

    final d3Date = DateTime(dep.year, dep.month, dep.day)
        .subtract(const Duration(days: 3))
        .add(const Duration(hours: 10));

    final d1EveningDate = DateTime(dep.year, dep.month, dep.day)
        .subtract(const Duration(days: 1))
        .add(const Duration(hours: 20));

    final checkinHours = AirlineCheckinService.resolveOpenHoursBefore(
      flight,
      countryTag: plan.countryTag,
    );
    final airlineInfo = AirlineCheckinService.resolve(flight);
    final airlineLabel = airlineInfo?.airlineName ?? flight.flightId;

    final alerts = <ScheduledAlertItem>[
      ScheduledAlertItem(
        id: 101,
        key: 'd3',
        title: '출국 3일 전 · 여권과 사전입국신고서를 점검하세요',
        body: '${plan.countryTag} 입국신고서와 eSIM·환전 준비 상태를 체크리스트에서 확인해 보세요.',
        scheduledAt: d3Date,
        enabled: plan.alertToggles['d3'] ?? true,
      ),
      ScheduledAlertItem(
        id: 102,
        key: 'checkin24h',
        title: '$airlineLabel 온라인 체크인 오픈 (출발 $checkinHours시간 전)',
        body: '모바일 체크인 후 발급된 탑승권 이미지를 앱의 [항공기 탑승] 단계에 저장해 두세요.',
        scheduledAt: dep.subtract(Duration(hours: checkinHours)),
        enabled: plan.alertToggles['checkin24h'] ?? true,
      ),
      ScheduledAlertItem(
        id: 108,
        key: 'd1Evening',
        title: '내일 출국 · 시간표 최종 점검 및 짐 챙기기',
        body: '내일 ${fmt.format(leaveHome)} 집 출발 예정입니다. 여권 실물, 보조배터리 기내 반입, 버스 시간표를 최종 확인하세요.',
        scheduledAt: d1EveningDate,
        enabled: plan.alertToggles['d1Evening'] ?? true,
      ),
      ScheduledAlertItem(
        id: 103,
        key: 'flight5h',
        title: '비행기 출발 5시간 전 · 운항 시각 및 혼잡도 확인',
        body: '${fmt.format(leaveHome)} 집 출발 예정입니다. 항공사 운항 변동 여부와 출국장 대기 현황을 확인하세요.',
        scheduledAt: dep.subtract(const Duration(hours: 5)),
        enabled: plan.alertToggles['flight5h'] ?? true,
      ),
      ScheduledAlertItem(
        id: 104,
        key: 'board1h',
        title: '$transportLabel 탑승 1시간 전 (${fmt.format(activeBoarding)} 기준)',
        body: '출발 정거장 위치와 탑승 예정 시각을 다시 한번 확인하고 외출 준비를 마무리하세요.',
        scheduledAt: activeBoarding.subtract(const Duration(hours: 1)),
        enabled: plan.alertToggles['board1h'] ?? true,
      ),
      ScheduledAlertItem(
        id: 105,
        key: 'leave15m',
        title: '집 출발 15분 전 · 여권 실물을 꼭 확인하세요',
        body: '${fmt.format(leaveHome)}에 출발해야 여유롭습니다. 여권, 지갑, 스마트폰, 창문·가스 단속을 최종 점검하세요.',
        scheduledAt: leaveHome.subtract(const Duration(minutes: 15)),
        enabled: plan.alertToggles['leave15m'] ?? true,
      ),
      ScheduledAlertItem(
        id: 106,
        key: 'leaveNow',
        title: '지금 집에서 출발할 시간입니다 (도보 ${plan.origin.walkMinutes}분)',
        body: '캐리어를 끌고 정류장으로 이동해 ${fmt.format(activeBoarding)} 탑승에 맞춰 주세요.',
        scheduledAt: leaveHome,
        enabled: plan.alertToggles['leaveNow'] ?? true,
      ),
      ScheduledAlertItem(
        id: 107,
        key: 'airportArrive',
        title: '인천공항 ${flight.terminal.code} 도착 · 체크인 및 공항 할 일',
        body: '카운터(${flight.checkinCounter}) 수속 후 가장 한산한 출국장으로 입장하세요.',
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
      subwayBoarding: recSubway,
      earlySubwayBoarding: earlySubway,
      activeBoardingTime: activeBoarding,
      activeAirportArrival: activeArrival,
      leaveHomeTime: leaveHome,
      startPrepTime: startPrep,
      isOutsideBusHours: outsideHours,
      isOutsideSubwayHours: outsideSubwayHours,
      isCustomBusTimeActive: customBoardingDt != null,
      isCustomSubwayTimeActive: customSubwayDt != null,
      isOfficialTimetableApplied: officialApplied,
      isSubwayTimetableApplied: subwayTimetableApplied,
      matchedOfficialStopName: matchedStopTable?.stopName,
      effectiveBusRideMinutes: busRideMin,
      effectiveSubwayRideMinutes: subwayRideMin,
      effectiveSubwayStationName: effectiveSubwayStation,
      effectiveSubwayRouteSummary: effectiveSubwayRoute,
      effectiveSubwayBreakdownSummary: effectiveSubwayBreakdown,
      effectiveSubwayFare: effectiveSubwayFare,
      effectiveSubwayTransferCount: effectiveSubwayTransfers,
      alerts: alerts,
    );
  }

  static CityStopTimetable? _matchCityStopTable(
    List<CityStopTimetable> tables, {
    String? preferredStopName,
    String homeAddress = '',
  }) {
    if (tables.isEmpty) return null;
    String norm(String s) => s
        .replaceAll(RegExp(r'\(.*?\)'), '')
        .replaceAll(RegExp(r'(역|동|구|주민센터|정류장|중앙차로|공항버스|\s+|[.·/-])'), '')
        .trim()
        .toLowerCase();

    if (preferredStopName != null && preferredStopName.trim().isNotEmpty) {
      final exact = tables
          .where(
            (t) =>
                t.stopName.toLowerCase() ==
                preferredStopName.trim().toLowerCase(),
          )
          .firstOrNull;
      if (exact != null) return exact;

      final tok = norm(preferredStopName);
      if (tok.isNotEmpty) {
        final hit = tables
            .where((t) {
              final cand = norm(t.stopName);
              return t.stopName.toLowerCase().contains(tok) ||
                  cand.contains(tok) ||
                  (cand.length >= 2 && tok.contains(cand));
            })
            .firstOrNull;
        if (hit != null) return hit;
      }
    }

    if (homeAddress.trim().isNotEmpty) {
      final tokens = homeAddress
          .split(RegExp(r'[\s,·/-]+'))
          .map(norm)
          .where((t) => t.length >= 2)
          .toList();
      for (final tok in tokens) {
        final hit = tables
            .where((t) {
              final cand = norm(t.stopName);
              return t.stopName.toLowerCase().contains(tok) ||
                  cand.contains(tok) ||
                  (cand.length >= 2 && tok.contains(cand));
            })
            .firstOrNull;
        if (hit != null) return hit;
      }
    }

    return tables.first;
  }

  static int _parseHHMM(String hhmm) {
    final parts = hhmm.trim().split(':');
    if (parts.length != 2) return 270;
    final h = int.tryParse(parts[0]) ?? 4;
    final m = int.tryParse(parts[1]) ?? 30;
    return h * 60 + m;
  }
}
