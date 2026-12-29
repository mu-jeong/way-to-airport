import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../widgets/all_buses_browser_sheet.dart';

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

    final busRideMin = stop.busRideMinutesFor(terminal);
    final subRideMin = stop.subwayRideMinutesFor(terminal);
    final isBusActive = plan.transportMode == TransportMode.bus;

    final earlyArrive = schedule.earlyBusBoarding.add(
      Duration(minutes: busRideMin),
    );
    final recArrive = schedule.recommendedBusBoarding.add(
      Duration(minutes: busRideMin),
    );
    final lateArrive = schedule.lateBusBoarding.add(
      Duration(minutes: busRideMin),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '🚌 공항버스 vs 🚇 지하철 비교',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            OutlinedButton.icon(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                  ),
                  builder: (_) => AllBusesBrowserSheet(
                    controller: controller,
                    terminal: terminal,
                    selectedStopId: stop.id,
                    onSelectOrigin: (picked) {
                      controller.changeOriginStop(
                        OriginLocation(
                          addressName: picked.addressName,
                          lat: picked.lat,
                          lng: picked.lng,
                          matchedStop: picked.matchedStop,
                          walkMinutes: plan.origin.walkMinutes,
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${picked.matchedStop.busNo}번 공항버스 기준으로 타임라인이 재계산되었습니다.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.list_alt, size: 16),
              label: const Text(
                '전체 버스 조회·변경',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '목표 공항 도착: ${hm.format(schedule.targetAirportArrival)} (이륙 ${(plan.arrivalBufferMinutes / 60).toStringAsFixed(1)}시간 전)',
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7280)),
        ),
        const SizedBox(height: 12),

        // 1. 공항버스 상세 카드
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isBusActive ? const Color(0xFFF8FBFF) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isBusActive
                  ? const Color(0xFF2563EB)
                  : const Color(0xFFE5E7EB),
              width: isBusActive ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '🚌 ${stop.busNo}번 (${stop.busType})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    PublicApiService.formatWon(stop.fare),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${stop.stationName} · 도보 ${plan.origin.walkMinutes}분 · 환승 없이 ${terminal.code} 직행(약 $busRideMin분)',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
              ),
              const SizedBox(height: 4),
              Text(
                '첫차 ${stop.firstBus} / 막차 ${stop.lastBus} · 배차간격 약 ${stop.intervalMin}분',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _busScheduleRow(
                      badge: '안전 앞차',
                      board: hm.format(schedule.earlyBusBoarding),
                      arrive: hm.format(earlyArrive),
                      color: const Color(0xFF059669),
                      selected: isBusActive && plan.useEarlySafeBus,
                      onTap: () => controller.setUseEarlySafeBus(true),
                    ),
                    const Divider(height: 10),
                    _busScheduleRow(
                      badge: '추천 배차',
                      board: hm.format(schedule.recommendedBusBoarding),
                      arrive: hm.format(recArrive),
                      color: const Color(0xFF2563EB),
                      selected: isBusActive && !plan.useEarlySafeBus,
                      onTap: () => controller.setUseEarlySafeBus(false),
                    ),
                    const Divider(height: 10),
                    _busScheduleRow(
                      badge: '다음 뒷차',
                      board: hm.format(schedule.lateBusBoarding),
                      arrive: hm.format(lateArrive),
                      color: const Color(0xFFDC2626),
                      selected: false,
                      note: '놓쳤을 때 대안',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () =>
                      controller.setTransportMode(TransportMode.bus),
                  style: FilledButton.styleFrom(
                    backgroundColor: isBusActive
                        ? const Color(0xFF2563EB)
                        : const Color(0xFF374151),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: Text(
                    isBusActive
                        ? '✓ 현재 공항버스 타임라인 적용 중'
                        : '공항버스로 타임라인 전환하기',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. 지하철 + 공항철도 대안 카드
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: !isBusActive ? const Color(0xFFF8FBFF) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: !isBusActive
                  ? const Color(0xFF2563EB)
                  : const Color(0xFFE5E7EB),
              width: !isBusActive ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '🚇 지하철 + 공항철도 (정시성 우수)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    PublicApiService.formatWon(stop.subwayFare),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF059669),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '경로: ${stop.subwayRoute} (환승 ${stop.subwayTransfers}회)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '권장 탑승: ${hm.format(schedule.subwayBoarding)} (${stop.subwayStation}) → ${hm.format(schedule.targetAirportArrival)} 공항 도착 (약 $subRideMin분)',
                style: const TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () =>
                      controller.setTransportMode(TransportMode.subway),
                  style: FilledButton.styleFrom(
                    backgroundColor: !isBusActive
                        ? const Color(0xFF2563EB)
                        : const Color(0xFF6B7280),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: Text(
                    !isBusActive
                        ? '✓ 현재 지하철+공항철도 타임라인 적용 중'
                        : '지하철+공항철도로 타임라인 전환',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 3. 인천공항 출국장별 실시간 대기 현황판
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '🏢 인천공항 ${terminal.code} 출국장 대기 현황',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    tooltip: '혼잡도 새로고침',
                    onPressed: () =>
                        controller.refreshCongestion(notifyIfSevere: false),
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                AppConfig.isSupabaseConfigured
                    ? '실시간 출국장 대기 현황 연동 중'
                    : '인천공항 표준 시간대별 대기 현황 안내',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 14),

              ...controller.gateCongestions.map((gate) => _gateProgressRow(gate)),

              const Divider(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      '🧪 출국장 "매우 혼잡" 경보 시뮬레이션',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Switch(
                    value: controller.simulateSevereCongestion,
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

  Widget _busScheduleRow({
    required String badge,
    required String board,
    required String arrive,
    required Color color,
    required bool selected,
    String? note,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$board 탑승',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
          Text(
            note != null ? '$arrive 도착 ($note)' : '$arrive 공항 도착',
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              color: selected ? color : const Color(0xFF4B5563),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gateProgressRow(GateCongestion gate) {
    Color barColor;
    if (gate.waitCount >= 250) {
      barColor = const Color(0xFFEF4444);
    } else if (gate.waitCount >= 160) {
      barColor = const Color(0xFFF59E0B);
    } else {
      barColor = const Color(0xFF10B981);
    }

    final ratio = (gate.waitCount / 400.0).clamp(0.08, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (gate.isBestChoice) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        '⚡ 최단 추천',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                '${gate.level} (${gate.waitCount}명 · 약 ${gate.estimatedWaitMinutes}분)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 9,
              backgroundColor: const Color(0xFFF1F5F9),
              color: barColor,
            ),
          ),
        ],
      ),
    );
  }
}
