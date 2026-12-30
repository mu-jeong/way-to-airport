import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/airline_checkin_service.dart';
import '../services/realtime_bus_location_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';
import '../widgets/bus_timetable_sheet.dart';
import '../widgets/schedule_time_edit_sheet.dart';
import '../widgets/visual_journey_timeline_card.dart';

class HomeTimelineTab extends StatelessWidget {
  final TripController controller;
  final VoidCallback onNavigateToChecklist;
  final VoidCallback onNavigateToTransport;

  const HomeTimelineTab({
    super.key,
    required this.controller,
    required this.onNavigateToChecklist,
    required this.onNavigateToTransport,
  });

  bool _isDepartureDayOrWithin18h(DateTime now, DateTime dep) {
    final sameDay =
        now.year == dep.year && now.month == dep.month && now.day == dep.day;
    final diff = dep.difference(now);
    return sameDay || (!diff.isNegative && diff <= const Duration(hours: 18));
  }

  @override
  Widget build(BuildContext context) {
    final plan = controller.activePlan!;
    final schedule = controller.schedule!;
    final stop = plan.origin.matchedStop;
    final hm = DateFormat('HH:mm');
    final dateFmt = DateFormat('M월 d일 (E)', 'ko_KR');
    final isBus = plan.transportMode == TransportMode.bus;
    final airlineCheckin = AirlineCheckinService.resolve(plan.flight);
    final isTodayWindow = _isDepartureDayOrWithin18h(
      controller.now,
      schedule.flightDeparture,
    );

    final undonePriority = plan.checklist
        .where((item) => !item.isDone)
        .take(4)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        _buildCongestionStatusCard(context, plan, schedule),
        const SizedBox(height: 12),

        _buildHeroCard(
          context: context,
          plan: plan,
          schedule: schedule,
          dateFmt: dateFmt,
          hm: hm,
          isBus: isBus,
          airlineCheckin: airlineCheckin,
        ),
        const SizedBox(height: 12),

        // 출발 당일에는 실시간 버스 위치(내 정류장까지 남은 정거장) 바로가기 카드 강조 노출
        if (isBus && isTodayWindow) ...[
          Builder(
            builder: (_) {
              final cachedLive = RealtimeBusLocationService.instance
                  .peekCachedSnapshot(stop.busNo);
              final liveEta = cachedLive?.officialEta;
              final stopLabel =
                  plan.selectedBoardingStopName ??
                  schedule.matchedOfficialStopName ??
                  '선택 정거장';
              final String liveSubText;
              if (liveEta != null && !liveEta.isServiceEnded) {
                liveSubText =
                    '$stopLabel 도착 예정: ${liveEta.firstBusEta} (${cachedLive!.fetchedAtHm} 확인 · 탭하여 새로고침)';
              } else if (cachedLive != null &&
                  cachedLive.approachingBuses.isNotEmpty) {
                final away =
                    cachedLive.approachingBuses.first.stopsAwayFromMyStop ?? 0;
                liveSubText = away == 0
                    ? '$stopLabel에 현재 공항행 버스가 정차 중이에요. 탭하여 상세 위치를 확인하세요.'
                    : '$stopLabel까지 $away정거장 전 접근 중 (${cachedLive.fetchedAtHm} 확인)';
              } else {
                liveSubText =
                    '출발 정거장($stopLabel)까지 몇 정거장 남았는지 실시간으로 확인해 보세요.';
              }

              return CleanCard(
                color: AppColors.primarySoft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                onTap: onNavigateToTransport,
                child: Row(
                  children: [
                    const Icon(
                      Icons.directions_bus_filled_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${stop.busNo}번 실시간 버스 위치 · 남은 정거장 확인',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            liveSubText.keepAll,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.subInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.primaryDark,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
        ],

        // 4단계 시각 일러스트 여정 타임라인 & 단계별 할 일 + 항공기 탑승 서류 보관함
        VisualJourneyTimelineCard(
          controller: controller,
          onOpenChecklistTab: onNavigateToChecklist,
        ),
        const SizedBox(height: 14),

        if (isBus && schedule.isOutsideBusHours)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: CleanCard(
              color: AppColors.amberSoft,
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '탑승 예정 시각이 ${stop.busNo}번 운행 시간(${stop.firstBus}~${stop.lastBus}) 밖이에요. 교통 탭에서 심야 공항버스(N6000~N6703)나 다른 이동 수단을 확인해 주세요.'
                          .keepAll,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.amber,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // 역산 출국 일정 카드
        CleanCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '세부 시간표 · 알림',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => ScheduleTimeEditSheet.show(
                          context,
                          controller: controller,
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: const Text(
                          '시각 수정',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _showAllAlertsSheet(context, schedule),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: const Text(
                          '알림 설정',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 공식 시간표 기본값 안내 + 실제 운행 변동 가능성 명시
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppColors.subInk,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isBus
                            ? '운수사 공식 시간표(${stop.formattedUpdatedAt} 기준)를 기본 반영하며, 항공사·운수사 사정 및 도로 상황에 따라 실제 시각과 다를 수 있습니다. 필요 시 [시각 수정]에서 바로 조정해 주세요.'
                                .keepAll
                            : '항공기 출발 시각은 항공사 사정에 따라 변경될 수 있으니 공식 안내 확인 후 변동 시 [시각 수정]에서 조정해 주세요.'
                                .keepAll,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.subInk,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              _timelineStep(
                time: hm.format(schedule.startPrepTime),
                title: '외출 준비 시작',
                subtitle: '여권과 보조배터리를 챙기고 항공편 운항 상태·혼잡도를 확인해요',
                alertKey: 'flight5h',
                alertLabel: '5시간 전',
                alertOn: plan.alertToggles['flight5h'] ?? true,
              ),
              _timelineStep(
                time: hm.format(schedule.leaveHomeTime),
                title: '집에서 출발',
                subtitle:
                    '출발 정거장까지 도보 ${plan.origin.walkMinutes}분과 대기 여유 5분을 반영했어요',
                alertKey: 'leave15m',
                alertLabel: '15분 전',
                alertOn: plan.alertToggles['leave15m'] ?? true,
                highlight: true,
              ),
              _timelineStep(
                time: hm.format(schedule.activeBoardingTime),
                title: isBus
                    ? '${stop.busNo}번 공항버스 탑승${schedule.isCustomBusTimeActive ? ' (직접 선택)' : (schedule.isOfficialTimetableApplied ? ' (공식 시간표)' : '')}'
                    : '${stop.subwayStation} 지하철 탑승',
                subtitle: isBus
                    ? '${plan.selectedBoardingStopName ?? schedule.matchedOfficialStopName ?? stop.stationName} · 약 ${schedule.effectiveBusRideMinutes}분 소요 (실제 교통 상황에 따라 상이)'
                    : '${stop.subwayRoute} · 약 ${stop.subwayRideMinutesFor(plan.flight.terminal)}분 소요',
                alertKey: 'board1h',
                alertLabel: '1시간 전',
                alertOn: plan.alertToggles['board1h'] ?? true,
                extraAction: isBus
                    ? Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            GestureDetector(
                              onTap: () => BusTimetableSheet.show(
                                context,
                                stop: stop,
                                terminal: plan.flight.terminal,
                                controller: controller,
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '시간표 · 정류장 변경',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 15,
                                    color: AppColors.primary,
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: onNavigateToTransport,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '실시간 버스 위치',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.green,
                                    ),
                                  ),
                                  SizedBox(width: 2),
                                  Icon(
                                    Icons.my_location_rounded,
                                    size: 13,
                                    color: AppColors.green,
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => LinkLauncher.open(
                                context,
                                stop.officialCityTimetableUrl,
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '운수사 공식 노선',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.subInk,
                                    ),
                                  ),
                                  SizedBox(width: 3),
                                  Icon(
                                    Icons.open_in_new_rounded,
                                    size: 13,
                                    color: AppColors.subInk,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : null,
              ),
              _timelineStep(
                time: hm.format(schedule.activeAirportArrival),
                title: '인천공항 ${plan.flight.terminal.code} 도착',
                subtitle:
                    '카운터 ${plan.flight.checkinCounter} 수속 · ${controller.bestGate?.gateName ?? '출국장'} 입장',
                alertKey: 'airportArrive',
                alertLabel: '도착 시',
                alertOn: plan.alertToggles['airportArrive'] ?? true,
              ),
              _timelineStep(
                time: hm.format(schedule.flightDeparture),
                title: '${plan.flight.flightId} 항공편 이륙',
                subtitle:
                    '${plan.flight.destination} · 항공사 출발 시각 변동 여부를 꼭 확인해 주세요',
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 여행 전날(출발 24시간 전)부터만 자동 노출되는 잠금화면·상단바 브리핑 스위치
        CleanCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '여행 전날부터 상단바 시간 단위 브리핑',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '며칠 남았을 때는 상태바를 비워두고 필요한 시점에만 푸시로 알려드리며, 출발 24시간 전부터 상단바 진행 안내가 켜집니다.'
                          .keepAll,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: plan.ongoingBannerEnabled,
                activeTrackColor: AppColors.primary,
                onChanged: (v) => controller.toggleOngoingBanner(v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 놓치기 쉬운 준비물 요약 카드
        CleanCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '챙겨야 할 준비물',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  TextButton(
                    onPressed: onNavigateToChecklist,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      '전체보기',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (undonePriority.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '모든 준비물을 빠짐없이 완료했어요.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.green,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                ...undonePriority.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () =>
                              controller.toggleChecklistItem(item.id),
                          child: Container(
                            width: 22,
                            height: 22,
                            margin: const EdgeInsets.only(top: 1),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.line,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GestureDetector(
                                onTap: () =>
                                    controller.toggleChecklistItem(item.id),
                                child: Text(
                                  item.title.keepAll,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                    height: 1.38,
                                  ),
                                ),
                              ),
                              if (item.hasLink) ...[
                                const SizedBox(height: 5),
                                GestureDetector(
                                  onTap: () => LinkLauncher.open(
                                    context,
                                    item.linkUrl!,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        item.linkLabel ?? '바로가기',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      const Icon(
                                        Icons.open_in_new_rounded,
                                        size: 13,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCongestionStatusCard(
    BuildContext context,
    TripPlan plan,
    ReverseSchedule schedule,
  ) {
    final severe = controller.hasSevereCongestion;
    final best = controller.bestGate;
    final hm = DateFormat('HH:mm');

    if (severe) {
      return CleanCard(
        color: AppColors.redSoft,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.red,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '인천공항 ${plan.flight.terminal.code} 출국장이 많이 붐벼요',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.red,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plan.useEarlySafeBus
                        ? '여유 있게 앞당긴 일정이 적용되어 있어요'
                        : '${hm.format(schedule.earlyBusBoarding)} 여유 탑승으로 앞당기는 것을 추천해요'
                              .keepAll,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.subInk,
                    ),
                  ),
                ],
              ),
            ),
            if (!plan.useEarlySafeBus)
              TextButton(
                onPressed: () => controller.setUseEarlySafeBus(true),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.red,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text(
                  '앞당기기',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
          ],
        ),
      );
    }

    return CleanCard(
      onTap: onNavigateToTransport,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.green,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              best != null
                  ? '${plan.flight.terminal.code} 출국장 원활 · ${best.gateName} 대기 약 ${best.estimatedWaitMinutes}분'
                  : '인천공항 ${plan.flight.terminal.code} 출국장 흐름이 원활해요',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: AppColors.muted,
          ),
        ],
      ),
    );
  }

  /// 며칠 남았을 때는 이벤트 중심 D-Day 안내로 피로감을 줄이고,
  /// 여행 전날(출발 24시간 이내)부터는 시간·분 단위 카운트다운으로 전환
  Widget _buildHeroCard({
    required BuildContext context,
    required TripPlan plan,
    required ReverseSchedule schedule,
    required DateFormat dateFmt,
    required DateFormat hm,
    required bool isBus,
    required AirlineCheckinInfo? airlineCheckin,
  }) {
    final now = controller.now;
    final untilFlight = schedule.flightDeparture.difference(now);
    final bool isMoreThan24hAway = untilFlight > const Duration(hours: 24);

    String subHeaderLabel;
    String mainStatusDisplay;

    if (isMoreThan24hAway) {
      final depDateOnly = DateTime(
        schedule.flightDeparture.year,
        schedule.flightDeparture.month,
        schedule.flightDeparture.day,
      );
      final todayOnly = DateTime(now.year, now.month, now.day);
      final dDays = depDateOnly.difference(todayOnly).inDays;

      final upcomingAlert = schedule.alerts
          .where((a) => a.enabled && a.scheduledAt.isAfter(now))
          .firstOrNull;

      if (upcomingAlert != null) {
        final nextFmt = DateFormat('M월 d일 HH:mm').format(
          upcomingAlert.scheduledAt,
        );
        subHeaderLabel = '다음 푸시 알림 · $nextFmt 예정';
      } else {
        subHeaderLabel =
            '여행 전날부터 시간 단위 카운트다운이 시작됩니다';
      }
      mainStatusDisplay =
          '출국 D-$dDays · ${hm.format(schedule.leaveHomeTime)} 집 출발';
    } else {
      DateTime targetTime;
      if (now.isBefore(schedule.leaveHomeTime)) {
        subHeaderLabel = '집에서 출발(${hm.format(schedule.leaveHomeTime)})까지';
        targetTime = schedule.leaveHomeTime;
      } else if (now.isBefore(schedule.activeBoardingTime)) {
        subHeaderLabel =
            '교통편 탑승(${hm.format(schedule.activeBoardingTime)})까지';
        targetTime = schedule.activeBoardingTime;
      } else if (now.isBefore(schedule.activeAirportArrival)) {
        subHeaderLabel =
            '인천공항 도착(${hm.format(schedule.activeAirportArrival)})까지';
        targetTime = schedule.activeAirportArrival;
      } else {
        subHeaderLabel = '비행기 이륙(${hm.format(schedule.flightDeparture)})까지';
        targetTime = schedule.flightDeparture;
      }

      final diff = targetTime.difference(now);
      if (diff.isNegative) {
        mainStatusDisplay = '여정이 시작되었어요';
      } else {
        final hh = diff.inHours;
        final mm = (diff.inMinutes % 60).toString().padLeft(2, '0');
        final ss = (diff.inSeconds % 60).toString().padLeft(2, '0');
        mainStatusDisplay = hh > 0 ? '$hh시간 $mm분' : '$mm분 $ss초';
      }
    }

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFF191F28),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${dateFmt.format(schedule.flightDeparture)} · ${plan.flight.flightId} ${plan.flight.destination}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => ScheduleTimeEditSheet.show(
                  context,
                  controller: controller,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '인천 ${plan.flight.terminal.code} · 시각 수정',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.edit_rounded,
                        size: 11,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            subHeaderLabel,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            mainStatusDisplay,
            style: TextStyle(
              color: Colors.white,
              fontSize: isMoreThan24hAway ? 23 : 29,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.7,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 18),
          Divider(color: Colors.white.withValues(alpha: 0.12), height: 1),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (airlineCheckin != null)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () =>
                      LinkLauncher.open(context, airlineCheckin.checkinUrl),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${airlineCheckin.airlineName} 체크인',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.open_in_new_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  isBus
                      ? '${plan.origin.matchedStop.busNo}번 공항버스'
                      : '지하철 · 공항철도',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (isBus)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _heroSegmentBtn(
                        label: '여유 ${hm.format(schedule.earlyBusBoarding)}',
                        active:
                            !schedule.isCustomBusTimeActive &&
                            plan.useEarlySafeBus,
                        onTap: () => controller.setUseEarlySafeBus(true),
                      ),
                      _heroSegmentBtn(
                        label:
                            '권장 ${hm.format(schedule.recommendedBusBoarding)}',
                        active:
                            !schedule.isCustomBusTimeActive &&
                            !plan.useEarlySafeBus,
                        onTap: () => controller.setUseEarlySafeBus(false),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroSegmentBtn({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active
                ? AppColors.ink
                : Colors.white.withValues(alpha: 0.75),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  /// 시간(HH:mm) 마지막 분 숫자가 절대 내려쓰기 되지 않도록 minWidth 58 + softWrap: false 보장
  Widget _timelineStep({
    required String time,
    required String title,
    required String subtitle,
    String? alertKey,
    String? alertLabel,
    bool alertOn = true,
    bool highlight = false,
    bool isLast = false,
    Widget? extraAction,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 58),
            child: Padding(
              padding: const EdgeInsets.only(top: 1, right: 8),
              child: Text(
                time,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: highlight ? AppColors.primary : AppColors.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          Column(
            children: [
              Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.only(top: 5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: highlight ? AppColors.primary : AppColors.surface,
                  border: Border.all(
                    color: highlight ? AppColors.primary : AppColors.muted,
                    width: 2.5,
                  ),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 1.5,
                    color: AppColors.lineLight,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 2 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title.keepAll,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: highlight
                                ? AppColors.primaryDark
                                : AppColors.ink,
                          ),
                        ),
                      ),
                      if (alertKey != null && alertLabel != null)
                        GestureDetector(
                          onTap: () => controller.toggleAlert(alertKey),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: alertOn
                                  ? AppColors.primarySoft
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  alertOn
                                      ? Icons.notifications_active_rounded
                                      : Icons.notifications_off_outlined,
                                  size: 12,
                                  color: alertOn
                                      ? AppColors.primary
                                      : AppColors.muted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  alertOn ? alertLabel : '꺼짐',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: alertOn
                                        ? AppColors.primaryDark
                                        : AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle.keepAll,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.subInk,
                      height: 1.4,
                    ),
                  ),
                  ?extraAction,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAllAlertsSheet(BuildContext context, ReverseSchedule schedule) {
    final dtFmt = DateFormat('M월 d일 HH:mm');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: controller,
          builder: (_, _) {
            final currentSchedule = controller.schedule ?? schedule;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppColors.line,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const Text(
                      '시점별 푸시 알림 설정',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '며칠 전에는 이벤트 시점마다, 여행 전날부터는 출발 일정에 맞춰 필요한 순간에 푸시로 알려드립니다.'
                          .keepAll,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.subInk,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: currentSchedule.alerts.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final a = currentSchedule.alerts[idx];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        a.title.keepAll,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        dtFmt.format(a.scheduledAt),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    controller.sendSampleNotification(a);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('테스트 알림을 보냈어요.'),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    '테스트',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: a.enabled,
                                  activeTrackColor: AppColors.primary,
                                  onChanged: (_) =>
                                      controller.toggleAlert(a.key),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
