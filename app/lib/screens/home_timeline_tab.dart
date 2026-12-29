import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../utils/link_launcher.dart';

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

  @override
  Widget build(BuildContext context) {
    final plan = controller.activePlan!;
    final schedule = controller.schedule!;
    final stop = plan.origin.matchedStop;
    final hm = DateFormat('HH:mm');
    final dateFmt = DateFormat('M월 d일 (E)', 'ko_KR');
    final isBus = plan.transportMode == TransportMode.bus;

    final undonePriority = plan.checklist
        .where((item) => !item.isDone)
        .take(4)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildCongestionBanner(context, plan, schedule),
        const SizedBox(height: 12),

        _buildHeroCountdownCard(
          plan: plan,
          schedule: schedule,
          dateFmt: dateFmt,
          hm: hm,
          isBus: isBus,
        ),
        const SizedBox(height: 12),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.screen_lock_portrait,
                color: Color(0xFF2563EB),
                size: 22,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '잠금화면 · 상단바 실시간 진행 브리핑',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '앱을 켜지 않아도 다음 출발 시각을 상단바에 고정 표시',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ),
              Switch(
                value: plan.ongoingBannerEnabled,
                activeTrackColor: const Color(0xFF2563EB),
                onChanged: (v) => controller.toggleOngoingBanner(v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (isBus && schedule.isOutsideBusHours)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Text(
              '⚠️ 목표 시각이 ${stop.busNo}번 일반 운행시간(${stop.firstBus}~${stop.lastBus}) 외입니다. [교통·혼잡도] 탭의 전체 버스 조회에서 심야 공항버스(N6000~N6703)나 택시 대안을 확인해 주세요.',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

        // 세로형 역산 타임라인 카드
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
                  const Text(
                    '⏱️ 역산 출국 타임라인',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAllAlertsSheet(context, schedule),
                    icon: const Icon(Icons.notifications_active, size: 15),
                    label: const Text(
                      '7단계 알림 관리·테스트',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _timelineTile(
                time: hm.format(schedule.startPrepTime),
                title: '외출 준비 및 여권·보조배터리 점검',
                subtitle: '비행기 출발 5시간 전 혼잡도 브리핑 및 짐 마무리',
                alertKey: 'flight5h',
                alertLabel: '5시간전 알림',
                alertOn: plan.alertToggles['flight5h'] ?? true,
              ),
              _timelineTile(
                time: hm.format(schedule.leaveHomeTime),
                title: '집에서 현관 출발',
                subtitle:
                    '${plan.origin.addressName} → 캐리어 도보 ${plan.origin.walkMinutes}분 + 대기 5분',
                alertKey: 'leave15m',
                alertLabel: '15분전 알림',
                alertOn: plan.alertToggles['leave15m'] ?? true,
                highlight: true,
              ),
              _timelineTile(
                time: hm.format(schedule.activeBoardingTime),
                title: isBus
                    ? '${stop.busNo}번 공항버스 탑승'
                    : '${stop.subwayStation} 지하철·공항철도 탑승',
                subtitle: isBus
                    ? '${stop.stationName} · 약 ${stop.busRideMinutesFor(plan.flight.terminal)}분 소요 (다음 차 ${hm.format(schedule.lateBusBoarding)})'
                    : '${stop.subwayRoute} · 약 ${stop.subwayRideMinutesFor(plan.flight.terminal)}분 소요',
                alertKey: 'board1h',
                alertLabel: '1시간전 알림',
                alertOn: plan.alertToggles['board1h'] ?? true,
              ),
              _timelineTile(
                time: hm.format(schedule.activeAirportArrival),
                title: '인천공항 ${plan.flight.terminal.code} 도착',
                subtitle:
                    '체크인 카운터 ${plan.flight.checkinCounter} · 환전 수령 · ${controller.bestGate?.gateName ?? '출국장'} 입장',
                alertKey: 'airportArrive',
                alertLabel: '도착 알림',
                alertOn: plan.alertToggles['airportArrive'] ?? true,
              ),
              _timelineTile(
                time: hm.format(schedule.flightDeparture),
                title: '🛫 ${plan.flight.flightId} ${plan.flight.destination} 이륙',
                subtitle: '${plan.flight.airline} · 출발 20분 전 탑승구 도착 필수',
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 우선순위 체크리스트 미니 카드 (링크 버튼 연동 포함)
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
                  const Text(
                    '🔥 지금 챙겨야 할 필수 체크리스트',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  TextButton(
                    onPressed: onNavigateToChecklist,
                    child: const Text('전체보기 →'),
                  ),
                ],
              ),
              if (undonePriority.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '🎉 모든 출국 준비물을 완벽하게 체크하셨습니다!',
                    style: TextStyle(
                      color: Color(0xFF059669),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                ...undonePriority.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: item.isDone,
                          visualDensity: VisualDensity.compact,
                          onChanged: (_) =>
                              controller.toggleChecklistItem(item.id),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GestureDetector(
                                  onTap: () =>
                                      controller.toggleChecklistItem(item.id),
                                  child: Text(
                                    item.title,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      item.tag,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: item.isUrgent
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFF2563EB),
                                      ),
                                    ),
                                    if (item.hasLink)
                                      InkWell(
                                        onTap: () => LinkLauncher.open(
                                          context,
                                          item.linkUrl!,
                                        ),
                                        child: Text(
                                          '${item.linkLabel ?? '바로가기'} ↗',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF1D4ED8),
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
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

  Widget _buildCongestionBanner(
    BuildContext context,
    TripPlan plan,
    ReverseSchedule schedule,
  ) {
    final severe = controller.hasSevereCongestion;
    final best = controller.bestGate;
    final hm = DateFormat('HH:mm');

    if (severe) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '인천공항 ${plan.flight.terminal.code} 출국장 매우 혼잡',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                  Text(
                    plan.useEarlySafeBus
                        ? '이미 한 대 앞선 안전 배차가 적용되어 있습니다.'
                        : '한 대 앞선 ${hm.format(schedule.earlyBusBoarding)} 공항버스 탑승을 권장해요.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),
            if (!plan.useEarlySafeBus)
              FilledButton(
                onPressed: () => controller.setUseEarlySafeBus(true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 34),
                ),
                child: const Text(
                  '앞차로 변경',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: onNavigateToTransport,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                best != null
                    ? '인천공항 ${plan.flight.terminal.code} 원활 · ${best.gateName} 가장 빠름 (약 ${best.estimatedWaitMinutes}분)'
                    : '인천공항 ${plan.flight.terminal.code} 출국장 혼잡도 원활',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF065F46),
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: Color(0xFF059669),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCountdownCard({
    required TripPlan plan,
    required ReverseSchedule schedule,
    required DateFormat dateFmt,
    required DateFormat hm,
    required bool isBus,
  }) {
    final now = controller.now;
    String nextActionLabel;
    DateTime targetTime;

    if (now.isBefore(schedule.leaveHomeTime)) {
      nextActionLabel = '🏠 집에서 현관 출발(${hm.format(schedule.leaveHomeTime)})까지';
      targetTime = schedule.leaveHomeTime;
    } else if (now.isBefore(schedule.activeBoardingTime)) {
      nextActionLabel =
          '🚌 교통편 탑승(${hm.format(schedule.activeBoardingTime)})까지';
      targetTime = schedule.activeBoardingTime;
    } else if (now.isBefore(schedule.activeAirportArrival)) {
      nextActionLabel =
          '🏢 인천공항 도착(${hm.format(schedule.activeAirportArrival)})까지';
      targetTime = schedule.activeAirportArrival;
    } else {
      nextActionLabel = '🛫 비행기 이륙(${hm.format(schedule.flightDeparture)})까지';
      targetTime = schedule.flightDeparture;
    }

    final diff = targetTime.difference(now);
    String timerDisplay;
    if (diff.isNegative) {
      timerDisplay = '출국 여정 진행 완료';
    } else if (diff.inDays >= 1) {
      final hours = diff.inHours % 24;
      final mins = diff.inMinutes % 60;
      timerDisplay = 'D-${diff.inDays}일 $hours시간 $mins분';
    } else {
      final hh = diff.inHours.toString().padLeft(2, '0');
      final mm = (diff.inMinutes % 60).toString().padLeft(2, '0');
      final ss = (diff.inSeconds % 60).toString().padLeft(2, '0');
      timerDisplay = '$hh시간 $mm분 $ss초';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF0284C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${dateFmt.format(schedule.flightDeparture)} · ${plan.flight.flightId} (${plan.flight.destination})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '인천 ${plan.flight.terminal.code}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            nextActionLabel,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            timerDisplay,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: 0.2), height: 1),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isBus
                    ? '🚌 ${plan.origin.matchedStop.busNo}번 공항버스'
                    : '🚇 지하철+공항철도',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (isBus)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      _busTogglePill(
                        label: '안전 앞차 (${hm.format(schedule.earlyBusBoarding)})',
                        active: plan.useEarlySafeBus,
                        onTap: () => controller.setUseEarlySafeBus(true),
                      ),
                      _busTogglePill(
                        label: '추천 (${hm.format(schedule.recommendedBusBoarding)})',
                        active: !plan.useEarlySafeBus,
                        onTap: () => controller.setUseEarlySafeBus(false),
                      ),
                    ],
                  ),
                )
              else
                TextButton(
                  onPressed: onNavigateToTransport,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('공항버스와 비교 →'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _busTogglePill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active
                ? const Color(0xFF1D4ED8)
                : Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }

  Widget _timelineTile({
    required String time,
    required String title,
    required String subtitle,
    String? alertKey,
    String? alertLabel,
    bool alertOn = true,
    bool highlight = false,
    bool isLast = false,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 46,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                time,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: highlight
                      ? const Color(0xFF1D4ED8)
                      : const Color(0xFF111827),
                ),
              ),
            ),
          ),
          Column(
            children: [
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: highlight ? const Color(0xFF2563EB) : Colors.white,
                  border: Border.all(
                    color: const Color(0xFF2563EB),
                    width: 3,
                  ),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: const Color(0xFFE5E7EB),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: highlight
                                ? const Color(0xFF1D4ED8)
                                : const Color(0xFF111827),
                          ),
                        ),
                      ),
                      if (alertKey != null && alertLabel != null)
                        InkWell(
                          onTap: () => controller.toggleAlert(alertKey),
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: alertOn
                                  ? const Color(0xFFEFF6FF)
                                  : const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: alertOn
                                    ? const Color(0xFFBFDBFE)
                                    : const Color(0xFFE5E7EB),
                              ),
                            ),
                            child: Text(
                              alertOn ? '🔔 $alertLabel' : '🔕 꺼짐',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: alertOn
                                    ? const Color(0xFF2563EB)
                                    : const Color(0xFF6B7280),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7280),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAllAlertsSheet(BuildContext context, ReverseSchedule schedule) {
    final dtFmt = DateFormat('M/d HH:mm');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: controller,
          builder: (_, _) {
            final currentSchedule = controller.schedule ?? schedule;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '🔔 예약된 시점별 알림 & 즉시 테스트',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '모든 알림은 스마트폰 내부에 자동 예약됩니다. [테스트]를 누르면 실제 푸시 알림이 즉시 울립니다.',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF6B7280)),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: currentSchedule.alerts.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final a = currentSchedule.alerts[idx];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(
                              a.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              '예약 시각: ${dtFmt.format(a.scheduledAt)}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OutlinedButton(
                                  onPressed: () {
                                    controller.sendSampleNotification(a);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '상단 알림창으로 테스트 푸시 알림을 보냈습니다!',
                                        ),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  child: const Text(
                                    '테스트',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                                Switch(
                                  value: a.enabled,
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
