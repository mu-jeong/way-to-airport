import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/airline_checkin_service.dart';
import '../services/travel_document_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';
import 'bus_timetable_sheet.dart';
import 'subway_timetable_sheet.dart';

/// 집 출발 -> 버스/지하철 탑승 -> 공항 수속 -> 비행기 탑승 4단계 시각 일러스트 여정 맵
/// 각 일러스트 스테이션을 터치하면 해당 시점의 핵심 가이드와 해야 할 일(체크리스트·바로가기)이 펼쳐집니다.
class VisualJourneyTimelineCard extends StatefulWidget {
  final TripController controller;
  final VoidCallback onOpenChecklistTab;

  const VisualJourneyTimelineCard({
    super.key,
    required this.controller,
    required this.onOpenChecklistTab,
  });

  @override
  State<VisualJourneyTimelineCard> createState() =>
      _VisualJourneyTimelineCardState();
}

class _VisualJourneyTimelineCardState extends State<VisualJourneyTimelineCard> {
  int? _manualSelectedIdx;

  int _computeCurrentActiveStage(ReverseSchedule schedule, DateTime now) {
    if (now.isBefore(schedule.leaveHomeTime)) return 0;
    if (now.isBefore(schedule.activeBoardingTime)) return 1;
    if (now.isBefore(schedule.activeAirportArrival)) return 2;
    return 3;
  }

  bool _isPreviousDay(DateTime dt, DateTime flightDep) {
    final a = DateTime(dt.year, dt.month, dt.day);
    final b = DateTime(flightDep.year, flightDep.month, flightDep.day);
    return a.isBefore(b);
  }

  String _nodeTimeLabel(
    DateTime dt,
    DateTime flightDep,
    DateFormat hm,
  ) {
    if (_isPreviousDay(dt, flightDep)) {
      return '전날 ${hm.format(dt)}';
    }
    return hm.format(dt);
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = widget.controller.activePlan!;
    final schedule = widget.controller.schedule!;
    final stop = plan.origin.matchedStop;
    final isBus = plan.transportMode == TransportMode.bus;
    final hm = DateFormat('HH:mm');
    final now = widget.controller.now;
    final isMoreThan24hAway =
        schedule.flightDeparture.difference(now) > const Duration(hours: 24);

    final autoStage = _computeCurrentActiveStage(schedule, now);
    final selectedIdx = _manualSelectedIdx ?? autoStage;

    final stages = <_JourneyNodeMeta>[
      _JourneyNodeMeta(
        index: 0,
        label: isMoreThan24hAway ? '사전 준비' : '집 출발',
        time: _nodeTimeLabel(
          schedule.leaveHomeTime,
          schedule.flightDeparture,
          hm,
        ),
        kind: _JourneyArtKind.homeSuitcase,
        badgeCount: _tasksForStage(
          0,
          plan,
          isMoreThan24hAway: isMoreThan24hAway,
        ).where((e) => !e.isDone).length,
      ),
      _JourneyNodeMeta(
        index: 1,
        label: isBus ? '버스 탑승' : '전철 탑승',
        time: _nodeTimeLabel(
          schedule.activeBoardingTime,
          schedule.flightDeparture,
          hm,
        ),
        kind: isBus ? _JourneyArtKind.limousineBus : _JourneyArtKind.subway,
        badgeCount: _tasksForStage(
          1,
          plan,
          isMoreThan24hAway: isMoreThan24hAway,
        ).where((e) => !e.isDone).length,
      ),
      _JourneyNodeMeta(
        index: 2,
        label: '공항 수속',
        time: _nodeTimeLabel(
          schedule.activeAirportArrival,
          schedule.flightDeparture,
          hm,
        ),
        kind: _JourneyArtKind.airportTerminal,
        badgeCount: _tasksForStage(
          2,
          plan,
          isMoreThan24hAway: isMoreThan24hAway,
        ).where((e) => !e.isDone).length,
      ),
      _JourneyNodeMeta(
        index: 3,
        label: '항공기 탑승',
        time: hm.format(schedule.flightDeparture),
        kind: _JourneyArtKind.flightTakeoff,
        badgeCount: 0,
      ),
    ];

    return CleanCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '한눈에 보는 출국 여정',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
              Text(
                '단계를 눌러 할 일 확인',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 4단계 시각 일러스트 여정 노드 + 연결 도로/항로 트랙
          Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: 32,
                left: 42,
                right: 42,
                child: SizedBox(
                  height: 4,
                  child: CustomPaint(
                    painter: _JourneyTrackPainter(
                      activeProgressIndex: selectedIdx,
                      baseColor: AppColors.line,
                      activeColor: AppColors.primary,
                    ),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: stages.map((node) {
                  final isSelected = node.index == selectedIdx;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _manualSelectedIdx = node.index),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 66,
                                height: 66,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: isSelected
                                        ? (AppColors.isDark
                                            ? const [
                                                Color(0xFF1E3252),
                                                Color(0xFF182842),
                                              ]
                                            : const [
                                                Color(0xFFEAF3FF),
                                                Color(0xFFD8E9FF),
                                              ])
                                        : (AppColors.isDark
                                            ? const [
                                                Color(0xFF252D38),
                                                Color(0xFF1F2630),
                                              ]
                                            : const [
                                                Color(0xFFF7F8FA),
                                                Color(0xFFF0F3F7),
                                              ]),
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.lineLight,
                                    width: isSelected ? 2.2 : 1,
                                  ),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: AppColors.primary.withValues(
                                              alpha: 0.18,
                                            ),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: CustomPaint(
                                    painter: _JourneyIllustrationPainter(
                                      kind: node.kind,
                                      selected: isSelected,
                                      isDark: AppColors.isDark,
                                    ),
                                  ),
                                ),
                              ),
                              if (node.badgeCount > 0)
                                Positioned(
                                  right: -3,
                                  top: -3,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AppColors.primary
                                          : AppColors.subInk,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: AppColors.surface,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      '${node.badgeCount}',
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : AppColors.onInk,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            node.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isSelected
                                  ? AppColors.primaryDark
                                  : AppColors.subInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            node.time,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isSelected
                                  ? AppColors.ink
                                  : AppColors.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 16),

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _buildSelectedStageDetail(
              context: context,
              stageIdx: selectedIdx,
              plan: plan,
              schedule: schedule,
              stop: stop,
              isBus: isBus,
              isMoreThan24hAway: isMoreThan24hAway,
              hm: hm,
            ),
          ),
        ],
      ),
    );
  }

  List<ChecklistItem> _tasksForStage(
    int stageIdx,
    TripPlan plan, {
    required bool isMoreThan24hAway,
  }) {
    switch (stageIdx) {
      case 0:
        if (isMoreThan24hAway) {
          final preUndone = plan.checklist
              .where((e) => e.stage == ChecklistStage.preTrip && !e.isDone)
              .toList();
          return preUndone.take(3).toList();
        }
        return plan.checklist
            .where((e) => e.stage == ChecklistStage.departureDay && !e.isDone)
            .take(4)
            .toList();
      case 1:
        return plan.checklist
            .where(
              (e) =>
                  !e.isDone &&
                  (e.id == 'core_checkin' || e.id.startsWith('cnt_')) &&
                  e.hasLink,
            )
            .take(2)
            .toList();
      case 2:
        return plan.checklist
            .where((e) => e.stage == ChecklistStage.atAirport && !e.isDone)
            .take(3)
            .toList();
      default:
        return [];
    }
  }

  Widget _buildSelectedStageDetail({
    required BuildContext context,
    required int stageIdx,
    required TripPlan plan,
    required ReverseSchedule schedule,
    required TransportStop stop,
    required bool isBus,
    required bool isMoreThan24hAway,
    required DateFormat hm,
  }) {
    final tasks = _tasksForStage(
      stageIdx,
      plan,
      isMoreThan24hAway: isMoreThan24hAway,
    );
    final checkinHours = AirlineCheckinService.resolveOpenHoursBefore(
      plan.flight,
      countryTag: plan.countryTag,
    );
    final checkinOpenTime = schedule.flightDeparture.subtract(
      Duration(hours: checkinHours),
    );
    final checkinOpenFmt = DateFormat('M월 d일 HH:mm').format(checkinOpenTime);
    final airlineInfo = AirlineCheckinService.resolve(plan.flight);
    final leaveTimeLabel = _isPreviousDay(
          schedule.leaveHomeTime,
          schedule.flightDeparture,
        )
        ? '전날(${schedule.leaveHomeTime.month}/${schedule.leaveHomeTime.day}) ${hm.format(schedule.leaveHomeTime)}'
        : hm.format(schedule.leaveHomeTime);
    final boardTimeLabel = _isPreviousDay(
          schedule.activeBoardingTime,
          schedule.flightDeparture,
        )
        ? '전날(${schedule.activeBoardingTime.month}/${schedule.activeBoardingTime.day}) ${hm.format(schedule.activeBoardingTime)}'
        : hm.format(schedule.activeBoardingTime);

    String headerTitle;
    String headerDesc;
    Widget? stageQuickAction;

    if (stageIdx == 0) {
      if (isMoreThan24hAway) {
        headerTitle = '출국 전 미리 챙길 준비 ($leaveTimeLabel 집 출발 예정)';
        headerDesc =
            '출발 당일 허둥대지 않도록 여권·입국신고서·로밍 등 사전 준비를 먼저 마쳐 두세요.';
      } else {
        headerTitle = '$leaveTimeLabel 집에서 출발';
        headerDesc =
            '정류장까지 도보 ${plan.origin.walkMinutes}분과 대기 여유 5분을 포함한 시각이에요. 현관을 나서기 전 아래 핵심 항목을 점검하세요.';
      }
    } else if (stageIdx == 1) {
      final activeStopLabel =
          plan.selectedBoardingStopName ??
          schedule.matchedOfficialStopName ??
          stop.stationName;
      headerTitle = isBus
          ? '$boardTimeLabel ${stop.busNo}번 공항버스 탑승'
          : '$boardTimeLabel ${schedule.effectiveSubwayStationName} 전철 탑승';
      headerDesc = isBus
          ? '$activeStopLabel · 공항까지 약 ${schedule.effectiveBusRideMinutes}분 소요 예정이에요. 차 안에서 모바일 체크인과 입국신고서 QR을 미리 준비해 두면 편해요.'
          : '${schedule.effectiveSubwayRouteSummary} · 공항까지 총 약 ${schedule.effectiveSubwayRideMinutes}분(${schedule.effectiveSubwayBreakdownSummary}) 소요 예정이에요.';
      stageQuickAction = OutlinedButton.icon(
        onPressed: () {
          if (isBus) {
            BusTimetableSheet.show(
              context,
              stop: stop,
              terminal: plan.flight.terminal,
              controller: widget.controller,
            );
          } else {
            SubwayTimetableSheet.show(
              context,
              initialStationName: schedule.effectiveSubwayStationName,
              terminal: plan.flight.terminal,
              initialUseArexExpress: plan.useArexExpress,
              controller: widget.controller,
              activeBoardingHm: hm.format(schedule.activeBoardingTime),
            );
          }
        },
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          backgroundColor: AppColors.surface,
          side: BorderSide(color: AppColors.line),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: Icon(
          isBus ? Icons.schedule_rounded : Icons.train_rounded,
          size: 15,
        ),
        label: Text(
          isBus ? '공식 시간표 · 출발 정류장 변경' : '전철 경로 · 시간표 · 출발역 변경',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      );
    } else if (stageIdx == 2) {
      final best = widget.controller.bestGate;
      headerTitle =
          '${hm.format(schedule.activeAirportArrival)} 인천공항 ${plan.flight.terminal.code} 도착';
      headerDesc = best != null
          ? '체크인 카운터(${plan.flight.checkinCounter}) 수속 후 현재 대기 시간이 가장 짧은 ${best.gateName}(약 ${best.estimatedWaitMinutes}분)으로 입장하세요.'
          : '체크인 카운터(${plan.flight.checkinCounter})에서 수하물을 부치고 아래 공항 할 일을 진행해 주세요.';
    } else {
      final gateClose = hm.format(
        schedule.flightDeparture.subtract(const Duration(minutes: 20)),
      );
      headerTitle =
          '${hm.format(schedule.flightDeparture)} ${plan.flight.flightId} 항공기 이륙';
      headerDesc =
          '${plan.flight.destination}행 · 온라인 체크인은 출발 $checkinHours시간 전($checkinOpenFmt)부터 열리며, 탑승 마감($gateClose) 전까지 게이트에 도착해야 해요.';
      if (airlineInfo != null) {
        stageQuickAction = FilledButton.icon(
          onPressed: () => LinkLauncher.open(context, airlineInfo.checkinUrl),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 14),
          label: Text(
            '${airlineInfo.airlineName} 온라인 체크인 바로가기',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        );
      }
    }

    return Container(
      key: ValueKey<int>(stageIdx),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            headerTitle.keepAll,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            headerDesc.keepAll,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.subInk,
              height: 1.45,
            ),
          ),
          if (stageQuickAction != null) ...[
            const SizedBox(height: 10),
            stageQuickAction,
          ],

          if (tasks.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: AppColors.line),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  stageIdx == 1 ? '이동 중 모바일 체크 항목' : '지금 챙길 핵심 할 일',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.subInk,
                  ),
                ),
                GestureDetector(
                  onTap: widget.onOpenChecklistTab,
                  child: Text(
                    '전체 체크리스트 >',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...tasks.map(
              (item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () =>
                          widget.controller.toggleChecklistItem(item.id),
                      child: Container(
                        width: 21,
                        height: 21,
                        margin: const EdgeInsets.only(top: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: item.isDone
                              ? AppColors.primary
                              : AppColors.surface,
                          border: Border.all(
                            color: item.isDone
                                ? AppColors.primary
                                : AppColors.line,
                            width: 1.8,
                          ),
                        ),
                        child: item.isDone
                            ? const Icon(
                                Icons.check_rounded,
                                size: 13,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () => widget.controller
                                .toggleChecklistItem(item.id),
                            child: Text(
                              item.title.keepAll,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.38,
                                decoration: item.isDone
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: item.isDone
                                    ? AppColors.muted
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                          if (item.hasLink) ...[
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () =>
                                  LinkLauncher.open(context, item.linkUrl!),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    item.linkLabel ?? '바로가기',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.open_in_new_rounded,
                                    size: 12,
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
          ] else if (stageIdx == 3) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: AppColors.line),
            ),
            _staticTipRow('모바일 탑승권과 입국신고서 QR·PDF는 바로 아래 [탑승권 · 입국서류 보관함] 카드에서 원탭으로 열 수 있어요.'),
            const SizedBox(height: 6),
            _staticTipRow('보조배터리는 기내 선반에 넣지 말고 좌석 주머니나 몸에 직접 소지해 주세요.'),
            const SizedBox(height: 6),
            _staticTipRow('이륙 전 비행기 모드를 켜고, 현지 착륙 후 eSIM 데이터 로밍을 활성화하세요.'),
          ],
        ],
      ),
    );
  }

  Widget _staticTipRow(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Icon(Icons.circle, size: 5, color: AppColors.primary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text.keepAll,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.subInk,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// 홈 화면에서 숨기지 않고 언제든 1탭으로 탑승권 QR과 사전입국신고서를 꺼내 보는 전용 보관함 카드
class TravelDocumentsVaultCard extends StatelessWidget {
  final TripController controller;

  const TravelDocumentsVaultCard({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = controller.activePlan!;
    final bpPath = plan.boardingPassImagePath;
    final hasBpFile = bpPath != null && File(bpPath).existsSync();
    final savedCount = (hasBpFile ? 1 : 0) + plan.entryDocuments.length;

    return CleanCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '탑승권 · 입국서류 보관함',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
              SoftBadge(
                text: savedCount > 0 ? '보관 서류 $savedCount건' : '오프라인 열람 지원',
                backgroundColor: savedCount > 0
                    ? AppColors.greenSoft
                    : AppColors.surfaceSubtle,
                textColor: savedCount > 0 ? AppColors.green : AppColors.muted,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildStage3BoardingAndEntryVault(context, plan),
        ],
      ),
    );
  }

  /// 항공기 탑승 단계: 1) 항공권(탑승권) 이미지 보관/확대 보기 + 2) 국가별 사전입국신고서(공식 링크 · 사용자 링크 · PDF · QR 이미지)
  Widget _buildStage3BoardingAndEntryVault(
    BuildContext context,
    TripPlan plan,
  ) {
    final bpPath = plan.boardingPassImagePath;
    final hasBpFile = bpPath != null && File(bpPath).existsSync();
    final countryGuides = TravelDocumentService.resolveCountryGuides(
      countryTag: plan.countryTag,
      destination: plan.flight.destination,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 모바일 탑승권 · 항공권 이미지 카드
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.isDark ? AppColors.surfaceSubtle : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.lineLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.qr_code_2_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '모바일 항공권 · 탑승권 이미지',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                  if (hasBpFile)
                    SoftBadge(
                      text: '오프라인 열람 가능',
                      backgroundColor: AppColors.greenSoft,
                      textColor: AppColors.green,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                hasBpFile
                    ? '저장된 탑승권을 누르면 게이트에서 바로 스캔할 수 있도록 크게 확대됩니다.'
                        .keepAll
                    : '캡처한 모바일 탑승권(QR·바코드)이나 e-티켓 이미지를 저장해 두면 비행기 모드에서도 바로 불러올 수 있어요.'
                        .keepAll,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.subInk,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              if (hasBpFile) ...[
                GestureDetector(
                  onTap: () => _openFullScreenImageViewer(
                    context,
                    title: '${plan.flight.flightId} 항공권 · 탑승권',
                    imagePath: bpPath,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Image.file(
                          File(bpPath),
                          width: double.infinity,
                          height: 145,
                          fit: BoxFit.cover,
                        ),
                        Container(
                          margin: const EdgeInsets.all(8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.zoom_out_map_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                '크게 보기',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _pickBoardingPass(context),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text(
                        '다른 이미지로 교체',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          controller.removeBoardingPassImage(),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.red,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text(
                        '삭제',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _pickBoardingPass(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDark,
                      backgroundColor: AppColors.primarySoft,
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 17,
                    ),
                    label: const Text(
                      '항공권 · 탑승권 이미지 저장하기',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. 사전입국신고서 · 전자비자 보관함 (국가별 공식 웹 링크 + PDF / QR 이미지 / 직접 링크)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.isDark ? AppColors.surfaceSubtle : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.lineLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.assignment_turned_in_outlined,
                    size: 17,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '사전입국신고서 · 전자비자 보관함',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                '국가에 따라 온라인 웹 링크(QR) 또는 승인서 PDF로 발급됩니다. 공식 사이트 바로가기와 함께 발급받은 PDF·이미지를 한곳에 모아 두세요.'
                    .keepAll,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.subInk,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),

              // 국가 맞춤 공식 온라인 입국신고서 바로가기 목록
              ...countryGuides.map(
                (g) => Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => LinkLauncher.open(context, g.url),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.isDark
                            ? AppColors.surface
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.title,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  g.formatHint,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 14,
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // 사용자가 추가한 입국신고서 파일(PDF / QR 이미지) 및 전용 링크
              if (plan.entryDocuments.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: AppColors.lineLight),
                ),
                Text(
                  '내가 저장한 입국신고서 · 서류',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.subInk,
                  ),
                ),
                const SizedBox(height: 8),
                ...plan.entryDocuments.map(
                  (doc) => Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _openEntryDocument(context, doc),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                doc.formatBadge,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                doc.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () =>
                                  controller.removeEntryDocument(doc.id),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: AppColors.subInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickEntryFile(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: BorderSide(color: AppColors.line),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.upload_file_rounded, size: 15),
                      label: const Text(
                        'PDF · 이미지 추가',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _addCustomEntryLinkDialog(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        side: BorderSide(color: AppColors.line),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.add_link_rounded, size: 16),
                      label: const Text(
                        '신고서 링크 추가',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickBoardingPass(BuildContext context) async {
    final savedPath =
        await TravelDocumentService.pickAndSaveBoardingPassImage();
    if (savedPath == null) return;
    await controller.saveBoardingPassImage(savedPath);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('항공권 · 탑승권 이미지를 기기에 안전하게 저장했어요.')),
      );
    }
  }

  Future<void> _pickEntryFile(BuildContext context) async {
    final picked = await TravelDocumentService.pickAndSaveEntryFile();
    if (picked == null) return;
    await controller.addEntryDocumentFile(
      title: picked.fileName,
      savedLocalPath: picked.savedPath,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${picked.fileName} 파일을 보관함에 추가했어요.')),
      );
    }
  }

  Future<void> _addCustomEntryLinkDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '사전입국신고서 링크 추가',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                hintText: '제목 (예: 내 입국 QR 페이지, 전자입국카드)',
                filled: true,
                fillColor: AppColors.surfaceSubtle,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                hintText: 'https://...',
                filled: true,
                fillColor: AppColors.surfaceSubtle,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('저장'),
          ),
        ],
      ),
    );

    if (ok == true && urlCtrl.text.trim().isNotEmpty) {
      await controller.addEntryDocumentLink(
        title: titleCtrl.text.trim().isEmpty
            ? '사전입국신고서 링크'
            : titleCtrl.text.trim(),
        url: urlCtrl.text.trim(),
      );
    }
  }

  Future<void> _openEntryDocument(
    BuildContext context,
    EntryDeclarationDoc doc,
  ) async {
    if (doc.isLink) {
      await LinkLauncher.open(context, doc.pathOrUrl);
      return;
    }
    if (!File(doc.pathOrUrl).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('원본 파일을 찾을 수 없습니다. 다시 추가해 주세요.')),
      );
      return;
    }
    if (doc.isImage) {
      _openFullScreenImageViewer(
        context,
        title: doc.title,
        imagePath: doc.pathOrUrl,
      );
      return;
    }
    final err = await TravelDocumentService.openExternalFile(doc.pathOrUrl);
    if (err != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  void _openFullScreenImageViewer(
    BuildContext context, {
    required String title,
    required String imagePath,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5.0,
                  child: Center(
                    child: Image.file(
                      File(imagePath),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  '두 손가락으로 확대하여 QR · 바코드를 스캔할 수 있어요',
                  style: TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _JourneyArtKind {
  homeSuitcase,
  limousineBus,
  subway,
  airportTerminal,
  flightTakeoff,
}

class _JourneyNodeMeta {
  final int index;
  final String label;
  final String time;
  final _JourneyArtKind kind;
  final int badgeCount;

  const _JourneyNodeMeta({
    required this.index,
    required this.label,
    required this.time,
    required this.kind,
    required this.badgeCount,
  });
}

class _JourneyTrackPainter extends CustomPainter {
  final int activeProgressIndex;
  final Color baseColor;
  final Color activeColor;

  const _JourneyTrackPainter({
    required this.activeProgressIndex,
    required this.baseColor,
    required this.activeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      ..color = baseColor
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    // 점선 트랙
    const dashWidth = 5.0;
    const dashSpace = 4.5;
    double startX = 0;
    final y = size.height / 2;
    while (startX < size.width) {
      canvas.drawLine(
        Offset(startX, y),
        Offset((startX + dashWidth).clamp(0, size.width), y),
        basePaint,
      );
      startX += dashWidth + dashSpace;
    }

    if (activeProgressIndex > 0) {
      final activeWidth = (size.width / 3) * activeProgressIndex.clamp(0, 3);
      final activePaint = Paint()
        ..color = activeColor
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(0, y), Offset(activeWidth, y), activePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _JourneyTrackPainter oldDelegate) =>
      oldDelegate.activeProgressIndex != activeProgressIndex ||
      oldDelegate.baseColor != baseColor ||
      oldDelegate.activeColor != activeColor;
}

/// 4단계 커스텀 듀오톤 벡터 일러스트 페인터 (Toss / Triple 소프트 그래픽 스타일)
class _JourneyIllustrationPainter extends CustomPainter {
  final _JourneyArtKind kind;
  final bool selected;
  final bool isDark;

  const _JourneyIllustrationPainter({
    required this.kind,
    required this.selected,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final primary = selected
        ? (isDark ? const Color(0xFF59A0FF) : const Color(0xFF3182F6))
        : (isDark ? const Color(0xFF8C9BAE) : const Color(0xFF5B708B));
    final primaryDark = selected
        ? (isDark ? const Color(0xFF2B76E5) : const Color(0xFF1B64DA))
        : (isDark ? const Color(0xFF667588) : const Color(0xFF3E5067));
    final sky = selected
        ? const Color(0xFF90C2FF)
        : (isDark ? const Color(0xFF4B586A) : const Color(0xFFB8C4D4));
    final white = isDark ? const Color(0xFFE5ECF6) : Colors.white;

    switch (kind) {
      case _JourneyArtKind.homeSuitcase:
        // 뒤쪽 집 지붕 & 벽체
        final houseWall = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.14, h * 0.36, w * 0.46, h * 0.44),
          const Radius.circular(5),
        );
        canvas.drawRRect(houseWall, Paint()..color = white);
        final roofPath = Path()
          ..moveTo(w * 0.08, h * 0.40)
          ..lineTo(w * 0.37, h * 0.16)
          ..lineTo(w * 0.66, h * 0.40)
          ..close();
        canvas.drawPath(roofPath, Paint()..color = sky);

        // 캐리어 손잡이
        final handlePaint = Paint()
          ..color = primaryDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.56, h * 0.24, w * 0.16, h * 0.18),
            const Radius.circular(3),
          ),
          handlePaint,
        );

        // 앞쪽 하드 캐리어 본체
        final bagRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.46, h * 0.36, w * 0.36, h * 0.46),
          const Radius.circular(7),
        );
        canvas.drawRRect(bagRect, Paint()..color = primary);
        // 캐리어 세로 몰딩 디테일
        final groovePaint = Paint()
          ..color = white.withValues(alpha: 0.45)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(w * 0.58, h * 0.44),
          Offset(w * 0.58, h * 0.74),
          groovePaint,
        );
        canvas.drawLine(
          Offset(w * 0.70, h * 0.44),
          Offset(w * 0.70, h * 0.74),
          groovePaint,
        );
        // 바퀴 2개
        canvas.drawCircle(
          Offset(w * 0.53, h * 0.85),
          2.4,
          Paint()..color = primaryDark,
        );
        canvas.drawCircle(
          Offset(w * 0.75, h * 0.85),
          2.4,
          Paint()..color = primaryDark,
        );
        break;

      case _JourneyArtKind.limousineBus:
        // 도로 그림자
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.10, h * 0.78, w * 0.80, h * 0.07),
            const Radius.circular(4),
          ),
          Paint()..color = sky.withValues(alpha: 0.45),
        );
        // 리무진 버스 차체
        final busBody = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.08, h * 0.26, w * 0.84, h * 0.46),
          const Radius.circular(10),
        );
        canvas.drawRRect(busBody, Paint()..color = primary);
        // 파노라마 유리창
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.15, h * 0.33, w * 0.70, h * 0.19),
            const Radius.circular(5),
          ),
          Paint()..color = white,
        );
        // 측면 스카이 스트라이프
        canvas.drawRect(
          Rect.fromLTWH(w * 0.08, h * 0.56, w * 0.84, h * 0.06),
          Paint()..color = sky,
        );
        // 바퀴 2개
        for (final cx in [w * 0.26, w * 0.74]) {
          canvas.drawCircle(
            Offset(cx, h * 0.73),
            6.2,
            Paint()..color = primaryDark,
          );
          canvas.drawCircle(Offset(cx, h * 0.73), 2.6, Paint()..color = white);
        }
        break;

      case _JourneyArtKind.subway:
        // 전철 전면 일러스트
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.20, h * 0.16, w * 0.60, h * 0.62),
            const Radius.circular(12),
          ),
          Paint()..color = primary,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.27, h * 0.25, w * 0.46, h * 0.24),
            const Radius.circular(6),
          ),
          Paint()..color = white,
        );
        canvas.drawCircle(
          Offset(w * 0.34, h * 0.62),
          3.2,
          Paint()..color = white,
        );
        canvas.drawCircle(
          Offset(w * 0.66, h * 0.62),
          3.2,
          Paint()..color = white,
        );
        final railPaint = Paint()
          ..color = primaryDark
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(w * 0.24, h * 0.86),
          Offset(w * 0.34, h * 0.78),
          railPaint,
        );
        canvas.drawLine(
          Offset(w * 0.76, h * 0.86),
          Offset(w * 0.66, h * 0.78),
          railPaint,
        );
        break;

      case _JourneyArtKind.airportTerminal:
        // 뒤쪽 관제탑
        canvas.drawRect(
          Rect.fromLTWH(w * 0.66, h * 0.24, w * 0.10, h * 0.52),
          Paint()..color = sky,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.61, h * 0.16, w * 0.20, h * 0.11),
            const Radius.circular(4),
          ),
          Paint()..color = primaryDark,
        );
        // 인천공항 아치형 터미널 본관
        final termBody = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.10, h * 0.44, w * 0.68, h * 0.36),
          const Radius.circular(6),
        );
        canvas.drawRRect(termBody, Paint()..color = white);
        final archPath = Path()
          ..moveTo(w * 0.06, h * 0.46)
          ..quadraticBezierTo(w * 0.44, h * 0.24, w * 0.82, h * 0.46)
          ..lineTo(w * 0.78, h * 0.51)
          ..quadraticBezierTo(w * 0.44, h * 0.33, w * 0.10, h * 0.51)
          ..close();
        canvas.drawPath(archPath, Paint()..color = primary);
        // 유리 커튼월 창문
        for (final x in [0.22, 0.38, 0.54]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * x, h * 0.55, w * 0.11, h * 0.25),
              const Radius.circular(3),
            ),
            Paint()..color = sky.withValues(alpha: 0.65),
          );
        }
        break;

      case _JourneyArtKind.flightTakeoff:
        // 하단 구름
        canvas.drawCircle(
          Offset(w * 0.26, h * 0.76),
          8,
          Paint()..color = white,
        );
        canvas.drawCircle(
          Offset(w * 0.40, h * 0.74),
          10,
          Paint()..color = white,
        );
        canvas.drawCircle(
          Offset(w * 0.54, h * 0.77),
          7,
          Paint()..color = white,
        );

        // 대각선 상승 여객기 동체 및 날개
        canvas.save();
        canvas.translate(w * 0.50, h * 0.44);
        canvas.rotate(-0.55);

        // 주 날개
        final wingPath = Path()
          ..moveTo(-w * 0.06, 0)
          ..lineTo(-w * 0.16, -h * 0.26)
          ..lineTo(w * 0.04, -h * 0.04)
          ..lineTo(w * 0.04, h * 0.04)
          ..lineTo(-w * 0.16, h * 0.26)
          ..close();
        canvas.drawPath(wingPath, Paint()..color = sky);

        // 꼬리 날개
        final tailPath = Path()
          ..moveTo(-w * 0.28, 0)
          ..lineTo(-w * 0.36, -h * 0.15)
          ..lineTo(-w * 0.22, -h * 0.02)
          ..lineTo(-w * 0.22, h * 0.02)
          ..lineTo(-w * 0.36, h * 0.15)
          ..close();
        canvas.drawPath(tailPath, Paint()..color = primaryDark);

        // 여객기 동체
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: w * 0.66,
              height: h * 0.16,
            ),
            const Radius.circular(20),
          ),
          Paint()..color = primary,
        );
        canvas.restore();
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _JourneyIllustrationPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.selected != selected ||
      oldDelegate.isDark != isDark;
}
