import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/airline_checkin_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';
import '../widgets/bus_timetable_sheet.dart';
import '../widgets/schedule_time_edit_sheet.dart';
import '../widgets/subway_timetable_sheet.dart';
import '../widgets/visual_journey_timeline_card.dart';

class HomeTimelineTab extends StatefulWidget {
  final TripController controller;
  final int vaultFocusToken;
  final VoidCallback onNavigateToChecklist;
  final VoidCallback onNavigateToTransport;

  const HomeTimelineTab({
    super.key,
    required this.controller,
    this.vaultFocusToken = 0,
    required this.onNavigateToChecklist,
    required this.onNavigateToTransport,
  });

  @override
  State<HomeTimelineTab> createState() => _HomeTimelineTabState();
}

class _HomeTimelineTabState extends State<HomeTimelineTab> {
  final GlobalKey _vaultCardKey = GlobalKey();
  bool _highlightVault = false;

  TripController get controller => widget.controller;
  VoidCallback get onNavigateToChecklist => widget.onNavigateToChecklist;
  VoidCallback get onNavigateToTransport => widget.onNavigateToTransport;

  @override
  void initState() {
    super.initState();
    if (widget.vaultFocusToken > 0) {
      _scheduleScrollToVault();
    }
  }

  @override
  void didUpdateWidget(covariant HomeTimelineTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.vaultFocusToken != oldWidget.vaultFocusToken &&
        widget.vaultFocusToken > 0) {
      _scheduleScrollToVault();
    }
  }

  void _scheduleScrollToVault() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vaultCtx = _vaultCardKey.currentContext;
      if (vaultCtx != null) {
        Scrollable.ensureVisible(
          vaultCtx,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: 0.04,
        );
      }
      setState(() => _highlightVault = true);
      Future<void>.delayed(const Duration(milliseconds: 1800), () {
        if (mounted) {
          setState(() => _highlightVault = false);
        }
      });
    });
  }

  bool _isPreviousCalendarDay(DateTime dt, DateTime flightDep) {
    final a = DateTime(dt.year, dt.month, dt.day);
    final b = DateTime(flightDep.year, flightDep.month, flightDep.day);
    return a.isBefore(b);
  }

  String _formatTimeColumn(DateTime dt, DateTime flightDep, DateFormat hm) {
    if (_isPreviousCalendarDay(dt, flightDep)) {
      return '전날\n${hm.format(dt)}';
    }
    return hm.format(dt);
  }

  String _formatInlineTimeWithDay(
    DateTime dt,
    DateTime flightDep,
    DateFormat hm,
  ) {
    if (_isPreviousCalendarDay(dt, flightDep)) {
      return '전날(${dt.month}/${dt.day}) ${hm.format(dt)}';
    }
    return hm.format(dt);
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = controller.activePlan!;
    final schedule = controller.schedule!;
    final stop = plan.origin.matchedStop;
    final hm = DateFormat('HH:mm');
    final dateFmt = DateFormat('M월 d일 (E)', 'ko_KR');
    final isBus = plan.transportMode == TransportMode.bus;
    final airlineCheckin = AirlineCheckinService.resolve(plan.flight);
    final totalChecklistCount = plan.checklist.length;
    final doneChecklistCount = plan.checklist.where((e) => e.isDone).length;
    final undoneChecklistCount = totalChecklistCount - doneChecklistCount;

    return ListView(
      cacheExtent: 1500,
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

        // 4단계 시각 일러스트 여정 타임라인 & 현재 시점 맞춤 할 일
        VisualJourneyTimelineCard(
          controller: controller,
          onOpenChecklistTab: onNavigateToChecklist,
        ),
        const SizedBox(height: 14),

        // 숨기지 않고 홈에서 1탭으로 여는 모바일 탑승권 · 입국신고서 오프라인 보관함
        AnimatedContainer(
          key: _vaultCardKey,
          duration: const Duration(milliseconds: 280),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: _highlightVault
                ? Border.all(color: AppColors.primary, width: 2.2)
                : null,
          ),
          child: TravelDocumentsVaultCard(controller: controller),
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
                  Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '탑승 예정 시각이 ${stop.busNo}번 운행 시간(${stop.firstBus}~${stop.lastBus}) 밖이에요. 교통 탭에서 심야 공항버스(N6000~N6703)나 다른 이동 수단을 확인해 주세요.'
                          .keepAll,
                      style: TextStyle(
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

        if (!isBus && schedule.isOutsideSubwayHours)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: CleanCard(
              color: AppColors.amberSoft,
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '탑승 예정 시각이 ${schedule.effectiveSubwayStationName} 전철 첫차~막차 운행 시간 밖이에요. 교통 탭에서 심야 공항버스나 택시 이동을 함께 확인해 주세요.'
                          .keepAll,
                      style: TextStyle(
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
                  Text(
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
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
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
                            : '수도권 전철 역간 주행시간과 역별 차등 환승·배차 대기시간, 주간 DB 시간표를 반영했어요. 급행 배차나 열차 지연 시 [시각 수정]에서 바로 조정할 수 있습니다.'
                                .keepAll,
                        style: TextStyle(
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
                time: _formatTimeColumn(
                  schedule.startPrepTime,
                  schedule.flightDeparture,
                  hm,
                ),
                title: '외출 준비 시작',
                subtitle: '여권과 보조배터리를 챙기고 항공편 운항 상태·혼잡도를 확인해요',
                alertKey: 'flight5h',
                alertLabel: '5시간 전',
                alertOn: plan.alertToggles['flight5h'] ?? true,
              ),
              _timelineStep(
                time: _formatTimeColumn(
                  schedule.leaveHomeTime,
                  schedule.flightDeparture,
                  hm,
                ),
                title: _isPreviousCalendarDay(
                      schedule.leaveHomeTime,
                      schedule.flightDeparture,
                    )
                    ? '집에서 출발 (이륙 전날 밤 · ${schedule.leaveHomeTime.month}/${schedule.leaveHomeTime.day})'
                    : '집에서 출발',
                subtitle: isBus
                    ? '출발 정거장까지 도보 ${plan.origin.walkMinutes}분과 대기 여유 5분을 반영했어요'
                    : '${schedule.effectiveSubwayStationName}까지 도보 ${plan.origin.walkMinutes}분과 승강장 여유 5분을 반영했어요',
                alertKey: 'leave15m',
                alertLabel: '15분 전',
                alertOn: plan.alertToggles['leave15m'] ?? true,
                highlight: true,
              ),
              _timelineStep(
                time: _formatTimeColumn(
                  schedule.activeBoardingTime,
                  schedule.flightDeparture,
                  hm,
                ),
                title: isBus
                    ? '${stop.busNo}번 공항버스 탑승${schedule.isCustomBusTimeActive ? ' (직접 선택)' : (schedule.isOfficialTimetableApplied ? ' (공식 시간표)' : '')}'
                    : '${schedule.effectiveSubwayStationName} 지하철 · 공항철도 탑승${schedule.isCustomSubwayTimeActive ? ' (직접 선택)' : (schedule.isSubwayTimetableApplied ? ' (시간표 반영)' : '')}',
                subtitle: isBus
                    ? '${plan.selectedBoardingStopName ?? schedule.matchedOfficialStopName ?? stop.stationName} · 약 ${schedule.effectiveBusRideMinutes}분 소요 (실제 교통 상황에 따라 상이)'
                    : '${schedule.effectiveSubwayRouteSummary} · 총 약 ${schedule.effectiveSubwayRideMinutes}분 (${schedule.effectiveSubwayBreakdownSummary})',
                alertKey: 'board1h',
                alertLabel: '1시간 전',
                alertOn: plan.alertToggles['board1h'] ?? true,
                extraAction: Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (isBus) {
                            BusTimetableSheet.show(
                              context,
                              stop: stop,
                              terminal: plan.flight.terminal,
                              controller: controller,
                            );
                          } else {
                            SubwayTimetableSheet.show(
                              context,
                              initialStationName:
                                  schedule.effectiveSubwayStationName,
                              terminal: plan.flight.terminal,
                              initialUseArexExpress: plan.useArexExpress,
                              controller: controller,
                              activeBoardingHm: hm.format(
                                schedule.activeBoardingTime,
                              ),
                            );
                          }
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isBus
                                  ? Icons.schedule_rounded
                                  : Icons.train_rounded,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isBus
                                  ? '공식 시간표 · 정류장 변경'
                                  : '전철 경로 · 시간표 · 출발역 변경',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 15,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _timelineStep(
                time: _formatTimeColumn(
                  schedule.activeAirportArrival,
                  schedule.flightDeparture,
                  hm,
                ),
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
                    Text(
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
                      style: TextStyle(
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

        // 중복 나열을 덜어낸 슬림 체크리스트 진행률 요약 바 (체크리스트 탭 원탭 이동)
        CleanCard(
          onTap: onNavigateToChecklist,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          undoneChecklistCount == 0
                              ? '출국 준비 체크리스트를 모두 완료했어요'
                              : '출국 준비 체크리스트 · $undoneChecklistCount개 남음',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${plan.countryTag} · ${plan.companionTag} 맞춤 준비물 ($doneChecklistCount / $totalChecklistCount 완료)',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.subInk,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.subInk,
                  ),
                ],
              ),
              const SizedBox(height: 11),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: totalChecklistCount == 0
                      ? 0
                      : doneChecklistCount / totalChecklistCount,
                  minHeight: 7,
                  backgroundColor: AppColors.surfaceSubtle,
                  color: undoneChecklistCount == 0
                      ? AppColors.green
                      : AppColors.primary,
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
              decoration: BoxDecoration(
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
                    style: TextStyle(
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
                    style: TextStyle(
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
            decoration: BoxDecoration(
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
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          Icon(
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
      final leaveHeroText = _formatInlineTimeWithDay(
        schedule.leaveHomeTime,
        schedule.flightDeparture,
        hm,
      );
      mainStatusDisplay = '출국 D-$dDays · $leaveHeroText 집 출발';
    } else {
      DateTime targetTime;
      if (now.isBefore(schedule.leaveHomeTime)) {
        final leaveHeroText = _formatInlineTimeWithDay(
          schedule.leaveHomeTime,
          schedule.flightDeparture,
          hm,
        );
        subHeaderLabel = '집에서 출발($leaveHeroText)까지';
        targetTime = schedule.leaveHomeTime;
      } else if (now.isBefore(schedule.activeBoardingTime)) {
        final boardHeroText = _formatInlineTimeWithDay(
          schedule.activeBoardingTime,
          schedule.flightDeparture,
          hm,
        );
        subHeaderLabel = '교통편 탑승($boardHeroText)까지';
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
        color: AppColors.isDark
            ? const Color(0xFF1F2837)
            : const Color(0xFF191F28),
        borderRadius: BorderRadius.circular(24),
        border: AppColors.isDark
            ? Border.all(color: const Color(0xFF313F56))
            : null,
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
                      : '${schedule.effectiveSubwayStationName} · 공항철도',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
                      label:
                          '여유 ${hm.format(isBus ? schedule.earlyBusBoarding : schedule.earlySubwayBoarding)}',
                      active:
                          !(isBus
                              ? schedule.isCustomBusTimeActive
                              : schedule.isCustomSubwayTimeActive) &&
                          plan.useEarlySafeBus,
                      onTap: () => controller.setUseEarlySafeBus(true),
                    ),
                    _heroSegmentBtn(
                      label:
                          '권장 ${hm.format(isBus ? schedule.recommendedBusBoarding : schedule.subwayBoarding)}',
                      active:
                          !(isBus
                              ? schedule.isCustomBusTimeActive
                              : schedule.isCustomSubwayTimeActive) &&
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
                ? const Color(0xFF191F28)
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
                maxLines: 2,
                softWrap: false,
                style: TextStyle(
                  fontSize: time.contains('\n') ? 12.5 : 14,
                  height: 1.25,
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
                    style: TextStyle(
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
          builder: (sheetCtx, _) {
            AppColors.sync(sheetCtx);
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
                    Text(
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
                      style: TextStyle(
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
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        dtFmt.format(a.scheduledAt),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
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
