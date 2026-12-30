import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';
import '../widgets/all_buses_browser_sheet.dart';
import '../widgets/bus_timetable_sheet.dart';
import '../widgets/live_bus_position_card.dart';
import '../widgets/schedule_time_edit_sheet.dart';

class TransportCongestionTab extends StatelessWidget {
  final TripController controller;

  const TransportCongestionTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final plan = controller.activePlan!;
    final schedule = controller.schedule!;
    final stop = plan.origin.matchedStop;
    final terminal = plan.flight.terminal;
    final hm = DateFormat('HH:mm');

    final busRideMin = schedule.effectiveBusRideMinutes;
    final subRideMin = stop.subwayRideMinutesFor(terminal);
    final isBusActive = plan.transportMode == TransportMode.bus;

    final earlyArrive = schedule.earlyBusBoarding.add(
      Duration(minutes: busRideMin),
    );
    final recArrive = schedule.recommendedBusBoarding.add(
      Duration(minutes: busRideMin),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        // 1. 당일 실시간 버스 위치 & 내 정류장까지 남은 정거장 카드 (진입 시 1회 · 새로고침 시에만 조회)
        LiveBusPositionCard(controller: controller),
        const SizedBox(height: 14),

        // 2. 공항버스 공식 시간표 기본값 및 탑승 기준 비교 카드
        CleanCard(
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
                          ? AppColors.ink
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
                      style: const TextStyle(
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
                style: const TextStyle(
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
                style: const TextStyle(fontSize: 13, color: AppColors.subInk),
              ),
              const SizedBox(height: 12),

              // 공식 시간표 기본 반영 및 변동 가능성 안내 + 해당 노선 직결 공식 링크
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
                      '운수사 공식 홈페이지 시간표를 기본값으로 활용하며, 교통 상황·배차 조정으로 실제 운행 시각과 다를 수 있습니다.'
                          .keepAll,
                      style: const TextStyle(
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
                            onTap: () => LinkLauncher.open(
                              context,
                              stop.officialCityTimetableUrl,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    stop.officialCityTimetableLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 13,
                                  color: AppColors.primaryDark,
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
                          child: const Text(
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
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                          const SoftBadge(
                            text: '적용 중',
                            backgroundColor: Colors.white,
                            textColor: AppColors.primaryDark,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${hm.format(schedule.activeBoardingTime)} 탑승  →  ${hm.format(schedule.activeAirportArrival)} 공항 도착',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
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
                      onTap: () => controller.setUseEarlySafeBus(true),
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
                      onTap: () => controller.setUseEarlySafeBus(false),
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
                        side: const BorderSide(color: AppColors.line),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        '정류장별 시간표 보기',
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
        ),
        const SizedBox(height: 14),

        // 3. 지하철 · 공항철도 비교 카드
        CleanCard(
          padding: const EdgeInsets.all(20),
          border: !isBusActive
              ? Border.all(color: AppColors.primary, width: 1.5)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '지하철 · 공항철도 대안',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    PublicApiService.formatWon(stop.subwayFare),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                stop.subwayRoute.keepAll,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${hm.format(schedule.subwayBoarding)} ${stop.subwayStation} 탑승 → ${hm.format(schedule.targetAirportArrival)} 공항 도착 (약 $subRideMin분 · 환승 ${stop.subwayTransfers}회)'
                    .keepAll,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.subInk,
                  height: 1.4,
                ),
              ),
              if (isBusActive) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () =>
                        controller.setTransportMode(TransportMode.subway),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.subInk,
                      side: const BorderSide(color: AppColors.line),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: const Text(
                      '지하철 기준으로 일정 전환',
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
        ),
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
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        controller.refreshCongestion(notifyIfSevere: false),
                    icon: const Icon(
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
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 16),

              ...controller.gateCongestions.map(_gateRow),

              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      '출국장 혼잡 경보 알림 테스트',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.subInk,
                      ),
                    ),
                  ),
                  Switch(
                    value: controller.simulateSevereCongestion,
                    activeTrackColor: AppColors.primary,
                    onChanged: (val) => controller.refreshCongestion(
                      forceSimulateSevere: val,
                      notifyIfSevere: true,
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
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (gate.isBestChoice) ...[
                    const SizedBox(width: 6),
                    const SoftBadge(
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
