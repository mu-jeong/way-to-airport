import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/all_buses_browser_sheet.dart';
import '../widgets/bus_timetable_sheet.dart';
import '../widgets/schedule_time_edit_sheet.dart';
import '../widgets/subway_timetable_sheet.dart';

class TransportCongestionTab extends StatelessWidget {
  final TripController controller;

  const TransportCongestionTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = controller.activePlan!;
    final schedule = controller.schedule!;
    final stop = plan.origin.matchedStop;
    final terminal = plan.flight.terminal;
    final hm = DateFormat('HH:mm');

    final busRideMin = schedule.effectiveBusRideMinutes;
    final subRideMin = schedule.effectiveSubwayRideMinutes;
    final isBusActive = plan.transportMode == TransportMode.bus;

    final earlyArrive = schedule.earlyBusBoarding.add(
      Duration(minutes: busRideMin),
    );
    final recArrive = schedule.recommendedBusBoarding.add(
      Duration(minutes: busRideMin),
    );
    final subEarlyArrive = schedule.earlySubwayBoarding.add(
      Duration(minutes: subRideMin),
    );
    final subRecArrive = schedule.subwayBoarding.add(
      Duration(minutes: subRideMin),
    );

    final busCard = CleanCard(
          padding: const EdgeInsets.all(20),
          border: isBusActive
              ? Border.all(color: AppColors.primary, width: 1.5)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: stop.region == '심야'
                          ? (AppColors.isDark
                              ? const Color(0xFF333E4F)
                              : AppColors.ink)
                          : AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      stop.busNo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${stop.region} · 업데이트 ${stop.formattedUpdatedAt}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.subInk,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openBusSelector(context, plan),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      '다른 노선 찾기',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                (plan.selectedBoardingStopName ??
                        schedule.matchedOfficialStopName ??
                        stop.stationName)
                    .keepAll,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '첫차 ${stop.firstBus} ~ 막차 ${stop.lastBus} · ${terminal.code} 약 $busRideMin분 · ${PublicApiService.formatWon(stop.fare)}'
                    .keepAll,
                style: TextStyle(fontSize: 13, color: AppColors.subInk),
              ),
              const SizedBox(height: 12),

              // 공식 시간표 기본 반영 및 앱 내 정제 시간표 모달 진입
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '운수사 공식 시간표를 앱 내 정제 시간표로 기본 반영하며, 교통 상황·배차 조정으로 실제 운행 시각과 다를 수 있습니다.'
                          .keepAll,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.subInk,
                        height: 1.42,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: () => BusTimetableSheet.show(
                              context,
                              stop: stop,
                              terminal: terminal,
                              controller: controller,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: AppColors.primaryDark,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '${stop.busNo}번 공식 시간표 보기 ›',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => ScheduleTimeEditSheet.show(
                            context,
                            controller: controller,
                          ),
                          child: Text(
                            '시각 직접 수정 ›',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (isBusActive && schedule.isCustomBusTimeActive) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary, width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              plan.selectedBoardingStopName != null
                                  ? '선택한 ${plan.selectedBoardingStopName} 출발편'
                                  : '직접 지정한 버스 탑승 시각',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                          SoftBadge(
                            text: '적용 중',
                            backgroundColor: AppColors.surfaceElevated,
                            textColor: AppColors.primaryDark,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${hm.format(schedule.activeBoardingTime)} 탑승  →  ${hm.format(schedule.activeAirportArrival)} 공항 도착',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // 여유 탑승 기준 / 권장 탑승 기준 (가로 박스를 벗어나지 않는 2줄 레이아웃)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _boardingGuideRow(
                      badge: schedule.isOfficialTimetableApplied
                          ? '여유 탑승 (앞차 공식 시간표)'
                          : '여유 탑승 기준',
                      boardTime: hm.format(schedule.earlyBusBoarding),
                      arriveTime: hm.format(earlyArrive),
                      accent: AppColors.green,
                      selected:
                          isBusActive &&
                          !schedule.isCustomBusTimeActive &&
                          plan.useEarlySafeBus,
                      onTap: () async {
                        if (!isBusActive) {
                          await controller.setTransportMode(TransportMode.bus);
                        }
                        await controller.setUseEarlySafeBus(true);
                      },
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1),
                    ),
                    _boardingGuideRow(
                      badge: schedule.isOfficialTimetableApplied
                          ? '권장 탑승 (공식 시간표)'
                          : '권장 탑승 기준',
                      boardTime: hm.format(schedule.recommendedBusBoarding),
                      arriveTime: hm.format(recArrive),
                      accent: AppColors.primary,
                      selected:
                          isBusActive &&
                          !schedule.isCustomBusTimeActive &&
                          !plan.useEarlySafeBus,
                      onTap: () async {
                        if (!isBusActive) {
                          await controller.setTransportMode(TransportMode.bus);
                        }
                        await controller.setUseEarlySafeBus(false);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => BusTimetableSheet.show(
                        context,
                        stop: stop,
                        terminal: terminal,
                        controller: controller,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: BorderSide(color: AppColors.line),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        '공식 시간표 · 출발 정거장 변경',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (!isBusActive) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () =>
                            controller.setTransportMode(TransportMode.bus),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: const Text(
                          '버스로 일정 적용',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );

    final subwayCard = CleanCard(
      padding: const EdgeInsets.all(20),
      border: !isBusActive
          ? Border.all(color: AppColors.primary, width: 1.5)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '지하철 · 공항철도',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  !isBusActive ? '현재 적용 중' : '전철 경로 비교',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: !isBusActive ? AppColors.primary : AppColors.subInk,
                  ),
                ),
              ),
              Text(
                PublicApiService.formatWon(schedule.effectiveSubwayFare),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${schedule.effectiveSubwayStationName} → 인천공항 ${terminal.code}역',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            schedule.effectiveSubwayRouteSummary.keepAll,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '총 약 $subRideMin분 · ${schedule.effectiveSubwayBreakdownSummary}'
                .keepAll,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.subInk,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                _boardingGuideRow(
                  badge: schedule.isSubwayTimetableApplied
                      ? '여유 탑승 (앞선 열차 시간표)'
                      : '여유 탑승 기준 (15분 여유)',
                  boardTime: hm.format(schedule.earlySubwayBoarding),
                  arriveTime: hm.format(subEarlyArrive),
                  accent: AppColors.green,
                  selected:
                      !isBusActive &&
                      !schedule.isCustomSubwayTimeActive &&
                      plan.useEarlySafeBus,
                  onTap: () async {
                    if (isBusActive) {
                      await controller.setTransportMode(TransportMode.subway);
                    }
                    await controller.setUseEarlySafeBus(true);
                  },
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1),
                ),
                _boardingGuideRow(
                  badge: schedule.isSubwayTimetableApplied
                      ? '권장 탑승 (DB 시간표 반영)'
                      : '권장 탑승 기준',
                  boardTime: hm.format(schedule.subwayBoarding),
                  arriveTime: hm.format(subRecArrive),
                  accent: AppColors.primary,
                  selected:
                      !isBusActive &&
                      !schedule.isCustomSubwayTimeActive &&
                      !plan.useEarlySafeBus,
                  onTap: () async {
                    if (isBusActive) {
                      await controller.setTransportMode(TransportMode.subway);
                    }
                    await controller.setUseEarlySafeBus(false);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => SubwayTimetableSheet.show(
                    context,
                    initialStationName: schedule.effectiveSubwayStationName,
                    terminal: terminal,
                    initialUseArexExpress: plan.useArexExpress,
                    controller: controller,
                    activeBoardingHm: !isBusActive
                        ? hm.format(schedule.activeBoardingTime)
                        : null,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: BorderSide(color: AppColors.line),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  child: const Text(
                    '전철 시간표 · 출발역 변경',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (isBusActive) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        controller.setTransportMode(TransportMode.subway),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: const Text(
                      '전철로 일정 적용',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        if (isBusActive) ...[
          busCard,
          const SizedBox(height: 14),
          subwayCard,
        ] else ...[
          subwayCard,
          const SizedBox(height: 14),
          busCard,
        ],
        const SizedBox(height: 14),

        // 4. 인천공항 출국장 대기 현황 카드
        CleanCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '인천공항 ${terminal.code} 출국장 대기 현황',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        controller.refreshCongestion(notifyIfSevere: false),
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 20,
                      color: AppColors.subInk,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                terminal == AirportTerminal.t1
                    ? '인천국제공항공사 실시간 출국장 대기 데이터 기준'
                    : '제2터미널 시간대별 출국장 대기 안내',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 16),

              ...controller.gateCongestions.map(_gateRow),
            ],
          ),
        ),
      ],
    );
  }

  void _openBusSelector(BuildContext context, TripPlan plan) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => AllBusesBrowserSheet(
        controller: controller,
        terminal: plan.flight.terminal,
        selectedStopId: plan.origin.matchedStop.id,
        flightDeparture: plan.flight.departureDateTime,
        arrivalBufferMinutes: plan.arrivalBufferMinutes,
        onSelectOrigin: (picked) async {
          await controller.changeOriginStop(
            OriginLocation(
              addressName: picked.addressName,
              lat: picked.lat,
              lng: picked.lng,
              matchedStop: picked.matchedStop,
              walkMinutes: plan.origin.walkMinutes,
            ),
            confirmed: true,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('${picked.matchedStop.busNo}번 노선으로 변경되었어요.'),
              ),
            );
          }
        },
        onSelectOriginWithStopTime: (picked, stopName, hmTime) async {
          await controller.changeOriginStop(
            OriginLocation(
              addressName: picked.addressName,
              lat: picked.lat,
              lng: picked.lng,
              matchedStop: picked.matchedStop,
              walkMinutes: plan.origin.walkMinutes,
            ),
            confirmed: true,
            customBoardingHm: hmTime,
            selectedStopName: stopName,
          );
          if (context.mounted) {
            final detail = hmTime != null ? '$stopName $hmTime 출발' : stopName;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '${picked.matchedStop.busNo}번 ($detail) 일정으로 변경되었어요.',
                ),
              ),
            );
          }
        },
      ),
    );
  }

  Widget _boardingGuideRow({
    required String badge,
    required String boardTime,
    required String arriveTime,
    required Color accent,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 18,
                  color: selected ? accent : AppColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? AppColors.ink : AppColors.subInk,
                    ),
                  ),
                ),
                if (selected)
                  SoftBadge(
                    text: '적용 중',
                    backgroundColor: accent.withValues(alpha: 0.14),
                    textColor: accent,
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: Text(
                '$boardTime 탑승  →  $arriveTime 공항 도착',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? accent : AppColors.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gateRow(GateCongestion gate) {
    Color barColor = AppColors.green;
    if (gate.waitCount >= 250) {
      barColor = AppColors.red;
    } else if (gate.waitCount >= 150) {
      barColor = AppColors.amber;
    }
    final ratio = (gate.waitCount / 380.0).clamp(0.06, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    gate.gateName,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (gate.isBestChoice) ...[
                    const SizedBox(width: 6),
                    SoftBadge(
                      text: '최단 대기',
                      backgroundColor: AppColors.greenSoft,
                      textColor: AppColors.green,
                    ),
                  ],
                ],
              ),
              Text(
                '${gate.waitCount}명 · 약 ${gate.estimatedWaitMinutes}분',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: barColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: AppColors.surfaceSubtle,
              color: barColor,
            ),
          ),
        ],
      ),
    );
  }
}
