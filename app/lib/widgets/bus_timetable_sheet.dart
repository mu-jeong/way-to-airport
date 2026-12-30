import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../services/realtime_bus_location_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';

/// 공식 홈페이지 파싱 정류장별 시간표 + 인천공항공사 API 경유지·귀국 시간표 시트 (확인 모달 없이 즉시 반영 및 안내 명시)
class BusTimetableSheet extends StatefulWidget {
  final TransportStop stop;
  final AirportTerminal terminal;
  final TripController? controller;
  final String? initialStopName;
  final String? activeBoardingHm;
  final void Function(String stopName, String hmTime)? onPickStopTime;
  final void Function(String stopName)? onPickStopOnly;

  const BusTimetableSheet({
    super.key,
    required this.stop,
    required this.terminal,
    this.controller,
    this.initialStopName,
    this.activeBoardingHm,
    this.onPickStopTime,
    this.onPickStopOnly,
  });

  static void show(
    BuildContext context, {
    required TransportStop stop,
    required AirportTerminal terminal,
    TripController? controller,
    String? initialStopName,
    String? activeBoardingHm,
    void Function(String stopName, String hmTime)? onPickStopTime,
    void Function(String stopName)? onPickStopOnly,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => BusTimetableSheet(
        stop: stop,
        terminal: terminal,
        controller: controller,
        initialStopName: initialStopName,
        activeBoardingHm: activeBoardingHm,
        onPickStopTime: onPickStopTime,
        onPickStopOnly: onPickStopOnly,
      ),
    );
  }

  @override
  State<BusTimetableSheet> createState() => _BusTimetableSheetState();
}

class _BusTimetableSheetState extends State<BusTimetableSheet> {
  int _tabIdx = 0;
  bool _isWeekend = false;
  int _selectedCityStopIdx = 0;

  @override
  void initState() {
    super.initState();
    final preferred =
        widget.initialStopName ??
        widget.controller?.activePlan?.selectedBoardingStopName ??
        widget.controller?.schedule?.matchedOfficialStopName;
    if (preferred != null &&
        preferred.trim().isNotEmpty &&
        widget.stop.cityStopTimetables.isNotEmpty) {
      final exactIdx = widget.stop.cityStopTimetables.indexWhere(
        (t) => t.stopName.toLowerCase() == preferred.trim().toLowerCase(),
      );
      if (exactIdx >= 0) {
        _selectedCityStopIdx = exactIdx;
      } else {
        final fuzzyIdx = widget.stop.cityStopTimetables.indexWhere(
          (t) => RealtimeBusLocationService.isSameOrFuzzyStop(
            t.stopName,
            preferred,
          ),
        );
        if (fuzzyIdx >= 0) _selectedCityStopIdx = fuzzyIdx;
      }
    }
  }

  String? _resolveHighlightedHmForStop(String stopName) {
    if (widget.activeBoardingHm != null &&
        widget.activeBoardingHm!.trim().isNotEmpty) {
      final pref = widget.initialStopName;
      if (pref == null ||
          pref.trim().isEmpty ||
          RealtimeBusLocationService.isSameOrFuzzyStop(stopName, pref)) {
        return widget.activeBoardingHm!.trim();
      }
    }
    final plan = widget.controller?.activePlan;
    final schedule = widget.controller?.schedule;
    if (plan != null &&
        schedule != null &&
        plan.transportMode == TransportMode.bus &&
        plan.origin.matchedStop.id == widget.stop.id) {
      final activeStop =
          plan.selectedBoardingStopName ?? schedule.matchedOfficialStopName;
      if (activeStop == null ||
          RealtimeBusLocationService.isSameOrFuzzyStop(stopName, activeStop)) {
        return DateFormat('HH:mm').format(schedule.activeBoardingTime);
      }
    }
    return null;
  }

  Future<void> _handleTapRouteStopName(String stopName) async {
    if (stopName.contains('인천공항')) return;
    final tableIdx = widget.stop.cityStopTimetables.indexWhere(
      (t) => RealtimeBusLocationService.isSameOrFuzzyStop(t.stopName, stopName),
    );
    if (tableIdx >= 0) {
      setState(() => _selectedCityStopIdx = tableIdx);
      return;
    }

    if (widget.onPickStopOnly != null) {
      widget.onPickStopOnly!(stopName);
      Navigator.pop(context);
      return;
    }

    if (widget.controller != null && widget.controller!.activePlan != null) {
      await widget.controller!.updateHomeAndBoardingStop(
        selectedStopName: stopName,
        clearCustomBoarding: true,
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('출발 정거장을 [$stopName]으로 설정했어요.')),
        );
      }
    }
  }

  Future<void> _handleTapCityDepartureTime(
    String stopName,
    String hmTime,
  ) async {
    if (widget.onPickStopTime != null) {
      widget.onPickStopTime!(stopName, hmTime);
      Navigator.pop(context);
      return;
    }

    if (widget.controller != null && widget.controller!.activePlan != null) {
      await widget.controller!.confirmAndApplyBusSchedule(
        customBoardingHm: hmTime,
        selectedStopName: stopName,
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$stopName $hmTime 출발편을 일정에 적용했어요. (교통 상황에 따라 실제와 다를 수 있습니다)',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stop = widget.stop;
    final terminal = widget.terminal;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.86,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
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
                          SoftBadge(
                            text: '업데이트 ${stop.formattedUpdatedAt}',
                            backgroundColor: AppColors.surfaceSubtle,
                            textColor: AppColors.subInk,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '노선 시간표 및 경유 정류장'.keepAll,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (stop.apiCompany.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          '${stop.region} · ${stop.apiCompany}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: AppColors.subInk),
                ),
              ],
            ),
          ),

          // 상단 요약 메타
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _metaCol('첫차 · 막차', '${stop.firstBus} ~ ${stop.lastBus}'),
                  Container(width: 1, height: 26, color: AppColors.line),
                  _metaCol('성인 요금', PublicApiService.formatWon(stop.fare)),
                  Container(width: 1, height: 26, color: AppColors.line),
                  _metaCol(
                    '${terminal.code} 예상 소요',
                    '약 ${stop.busRideMinutesFor(terminal)}분',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _segmentTab(0, '출국 (시내 → 공항)'),
                  _segmentTab(1, '귀국 (${terminal.code} 출발)'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(),

          Expanded(
            child: _tabIdx == 0
                ? _buildOutboundCitySection(context, stop)
                : _buildInboundAirportApiTimetable(stop, terminal),
          ),
        ],
      ),
    );
  }

  Widget _segmentTab(int idx, String title) {
    final active = _tabIdx == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tabIdx = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? AppColors.ink : AppColors.subInk,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutboundCitySection(BuildContext context, TransportStop stop) {
    final parsedTables = stop.cityStopTimetables;
    final stopsList = stop.apiRouteStops;
    final canSelectTime =
        widget.controller != null || widget.onPickStopTime != null;

    final safeStopIdx = parsedTables.isEmpty
        ? 0
        : _selectedCityStopIdx.clamp(0, parsedTables.length - 1);

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '운수사 공식 시간표 기준 안내'.keepAll,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    '업데이트 ${stop.formattedUpdatedAt}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDark,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '운수사 홈페이지 공식 시간표를 기본값으로 제공하며, 도로 교통 상황 및 운수사 배차 사정에 따라 실제 도착 시각과 다를 수 있습니다. 출국 당일에는 교통 탭에서 실시간 버스 위치(남은 정거장)를 함께 확인해 주세요.'
                    .keepAll,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.subInk,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => LinkLauncher.open(
                    context,
                    stop.officialCityTimetableUrl,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text(
                    stop.officialCityTimetableLabel,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        if (parsedTables.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '정류장별 공식 출발 시간표',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              Text(
                '총 ${parsedTables.length}개 정류장',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            canSelectTime
                ? '탑승 정류장을 고른 뒤 원하는 출발 시각을 누르면 일정에 바로 반영됩니다.'.keepAll
                : '탑승 정류장을 선택하면 공식 출발 시간표를 확인할 수 있어요.'.keepAll,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.subInk,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.lineLight),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: safeStopIdx,
                isExpanded: true,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.ink,
                ),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
                items: List.generate(parsedTables.length, (i) {
                  final item = parsedTables[i];
                  return DropdownMenuItem<int>(
                    value: i,
                    child: Text(
                      '${i + 1}. ${item.stopName} (${item.times.length}회)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedCityStopIdx = val);
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 14),

          _buildHourlyTimetableGrid(
            times: parsedTables[safeStopIdx].times,
            highlightedHm: _resolveHighlightedHmForStop(
              parsedTables[safeStopIdx].stopName,
            ),
            onTapTime: canSelectTime
                ? (hm) => _handleTapCityDepartureTime(
                      parsedTables[safeStopIdx].stopName,
                      hm,
                    )
                : null,
          ),
          const SizedBox(height: 24),
        ],

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '전체 경유 정류장 순서',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            if (stopsList.isNotEmpty)
              Text(
                '총 ${stopsList.length}개 정류소',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (stopsList.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '주요 운행 구간: ${stop.stationName}'.keepAll,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.subInk,
                height: 1.45,
              ),
            ),
          )
        else
          ...List.generate(stopsList.length, (idx) {
            final name = stopsList[idx];
            final isAirport = name.contains('인천공항');
            final isLast = idx == stopsList.length - 1;
            final activeStop =
                widget.initialStopName ??
                widget.controller?.activePlan?.selectedBoardingStopName ??
                widget.controller?.schedule?.matchedOfficialStopName;
            final isCurrentStop =
                !isAirport &&
                activeStop != null &&
                RealtimeBusLocationService.isSameOrFuzzyStop(name, activeStop);
            final tappable =
                !isAirport &&
                (parsedTables.isNotEmpty ||
                    widget.onPickStopOnly != null ||
                    (widget.controller != null &&
                        widget.controller!.activePlan != null));

            return IntrinsicHeight(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: tappable ? () => _handleTapRouteStopName(name) : null,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: isCurrentStop ? 12 : 10,
                          height: isCurrentStop ? 12 : 10,
                          margin: const EdgeInsets.only(top: 5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isAirport || isCurrentStop
                                ? AppColors.primary
                                : AppColors.surface,
                            border: Border.all(
                              color: isAirport || isCurrentStop
                                  ? AppColors.primary
                                  : AppColors.muted,
                              width: 2,
                            ),
                          ),
                        ),
                        if (!isLast)
                          Expanded(
                            child: Container(
                              width: 1.5,
                              color: AppColors.line,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: isLast ? 4 : 13),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: isAirport || isCurrentStop
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: isAirport || isCurrentStop
                                      ? AppColors.primaryDark
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                            if (isCurrentStop)
                              const SoftBadge(
                                text: '출발 정거장',
                                backgroundColor: AppColors.primarySoft,
                                textColor: AppColors.primaryDark,
                              )
                            else if (tappable && parsedTables.isEmpty)
                              const Text(
                                '출발 지정',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildHourlyTimetableGrid({
    required List<String> times,
    String? highlightedHm,
    ValueChanged<String>? onTapTime,
  }) {
    final byHour = <String, List<String>>{};
    for (final t in times) {
      final h = t.split(':')[0];
      byHour.putIfAbsent(h, () => []).add(t);
    }
    final hours = byHour.keys.toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lineLight),
      ),
      child: Column(
        children: List.generate(hours.length, (idx) {
          final h = hours[idx];
          final slotList = byHour[h]!;
          return Column(
            children: [
              if (idx > 0)
                const Divider(height: 16, color: AppColors.lineLight),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 54,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '$h시',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: slotList.map((t) {
                        final isHighlighted =
                            highlightedHm != null && t == highlightedHm;
                        return InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: onTapTime != null ? () => onTapTime(t) : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isHighlighted
                                  ? AppColors.primary
                                  : (onTapTime != null
                                        ? AppColors.primarySoft
                                        : AppColors.surfaceSubtle),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              t,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isHighlighted
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                                color: isHighlighted
                                    ? Colors.white
                                    : (onTapTime != null
                                          ? AppColors.primaryDark
                                          : AppColors.ink),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildInboundAirportApiTimetable(
    TransportStop stop,
    AirportTerminal terminal,
  ) {
    final times = _isWeekend
        ? stop.apiWeekendTimesFor(terminal)
        : stop.apiWeekdayTimesFor(terminal);
    final rideLoc = stop.apiRideLocationFor(terminal);

    if (times.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            '등록된 ${terminal.code} 출발 상세 시간표 정보가 없는 노선입니다.\n출국 탭의 운수사 공식 노선 링크를 참고해 주세요.'
                .keepAll,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.muted,
              height: 1.5,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  rideLoc.isNotEmpty
                      ? '${terminal.code} 승차 위치: $rideLoc'
                      : '인천공항 ${terminal.code} 출발 공식 시간표',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              Row(
                children: [
                  _dayTypeChip('평일', !_isWeekend, () {
                    setState(() => _isWeekend = false);
                  }),
                  const SizedBox(width: 6),
                  _dayTypeChip('주말', _isWeekend, () {
                    setState(() => _isWeekend = true);
                  }),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
            child: _buildHourlyTimetableGrid(times: times),
          ),
        ),
      ],
    );
  }

  Widget _dayTypeChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.ink : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppColors.subInk,
          ),
        ),
      ),
    );
  }

  Widget _metaCol(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.ink,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
