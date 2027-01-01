import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';

/// 운수사 공식 홈페이지 및 인천공항공사 API 데이터를 모바일에 맞게 정제한 앱 내 공식 시간표 모달
class BusTimetableSheet extends StatefulWidget {
  final TransportStop stop;
  final AirportTerminal terminal;
  final TripController? controller;
  final String? initialStopName;
  final String? activeBoardingHm;
  final DateTime? flightDeparture;
  final int? arrivalBufferMinutes;
  final void Function(String stopName, String hmTime)? onPickStopTime;
  final void Function(String stopName)? onPickStopOnly;

  const BusTimetableSheet({
    super.key,
    required this.stop,
    required this.terminal,
    this.controller,
    this.initialStopName,
    this.activeBoardingHm,
    this.flightDeparture,
    this.arrivalBufferMinutes,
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
    DateTime? flightDeparture,
    int? arrivalBufferMinutes,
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
        flightDeparture: flightDeparture,
        arrivalBufferMinutes: arrivalBufferMinutes,
        onPickStopTime: onPickStopTime,
        onPickStopOnly: onPickStopOnly,
      ),
    );
  }

  @override
  State<BusTimetableSheet> createState() => _BusTimetableSheetState();
}

class _RecommendedSlots {
  final String? earlyHm;
  final DateTime? earlyArrive;
  final String? recommendedHm;
  final DateTime? recommendedArrive;
  final DateTime targetArrival;

  const _RecommendedSlots({
    this.earlyHm,
    this.earlyArrive,
    this.recommendedHm,
    this.recommendedArrive,
    required this.targetArrival,
  });
}

class _BusTimetableSheetState extends State<BusTimetableSheet> {
  int _tabIdx = 0;
  bool _isWeekend = false;
  int _selectedCityStopIdx = 0;
  bool _showAllRouteStops = false;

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
          (t) => TransportStop.isSameOrFuzzyStop(t.stopName, preferred),
        );
        if (fuzzyIdx >= 0) _selectedCityStopIdx = fuzzyIdx;
      }
    }
  }

  int _effectiveRideMinutes() {
    final plan = widget.controller?.activePlan;
    if (plan != null &&
        plan.origin.matchedStop.id == widget.stop.id &&
        plan.customBusRideMinutes != null) {
      return plan.customBusRideMinutes!;
    }
    return widget.stop.busRideMinutesFor(widget.terminal);
  }

  _RecommendedSlots? _computeRecommendedSlotsForTimes(List<String> times) {
    if (times.isEmpty) return null;
    final plan = widget.controller?.activePlan;
    final dep = widget.flightDeparture ?? plan?.flight.departureDateTime;
    final bufferMin =
        widget.arrivalBufferMinutes ?? plan?.arrivalBufferMinutes ?? 180;
    if (dep == null) return null;

    final rideMin = _effectiveRideMinutes();
    final targetArrival = dep.subtract(Duration(minutes: bufferMin));
    final cutoffBus = targetArrival.subtract(Duration(minutes: rideMin));

    final candidates = <({String hm, DateTime dt})>[];
    for (final dayOffset in const [-1, 0]) {
      final baseDay = DateTime(
        cutoffBus.year,
        cutoffBus.month,
        cutoffBus.day,
      ).add(Duration(days: dayOffset));
      for (final hmStr in times) {
        final mins = _parseHmMinutes(hmStr);
        if (mins == null) continue;
        candidates.add((
          hm: hmStr,
          dt: baseDay.add(Duration(minutes: mins)),
        ));
      }
    }
    candidates.sort((a, b) => a.dt.compareTo(b.dt));

    int bestIdx = -1;
    for (int i = 0; i < candidates.length; i++) {
      if (!candidates[i].dt.isAfter(cutoffBus)) {
        bestIdx = i;
      }
    }

    if (bestIdx < 0 ||
        cutoffBus.difference(candidates[bestIdx].dt).inMinutes > 180) {
      return _RecommendedSlots(targetArrival: targetArrival);
    }

    final rec = candidates[bestIdx];
    final early = bestIdx > 0 ? candidates[bestIdx - 1] : null;
    return _RecommendedSlots(
      earlyHm: early?.hm,
      earlyArrive: early?.dt.add(Duration(minutes: rideMin)),
      recommendedHm: rec.hm,
      recommendedArrive: rec.dt.add(Duration(minutes: rideMin)),
      targetArrival: targetArrival,
    );
  }

  int? _parseHmMinutes(String hm) {
    final parts = hm.trim().split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  String? _resolveHighlightedHmForStop(String stopName) {
    if (widget.activeBoardingHm != null &&
        widget.activeBoardingHm!.trim().isNotEmpty) {
      final pref = widget.initialStopName;
      if (pref == null ||
          pref.trim().isEmpty ||
          TransportStop.isSameOrFuzzyStop(stopName, pref)) {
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
          TransportStop.isSameOrFuzzyStop(stopName, activeStop)) {
        return DateFormat('HH:mm').format(schedule.activeBoardingTime);
      }
    }
    return null;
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

  Future<void> _handleTapRouteStopName(String stopName) async {
    if (stopName.contains('인천공항')) return;
    final tableIdx = widget.stop.cityStopTimetables.indexWhere(
      (t) => TransportStop.isSameOrFuzzyStop(t.stopName, stopName),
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

  Future<void> _openSearchableStopPicker(
    List<CityStopTimetable> tables,
    int currentIdx,
  ) async {
    String query = '';
    final pickedIdx = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            AppColors.sync(ctx);
            final q = query.trim().toLowerCase();
            final filteredIndices = <int>[];
            for (int i = 0; i < tables.length; i++) {
              if (q.isEmpty ||
                  tables[i].stopName.toLowerCase().contains(q)) {
                filteredIndices.add(i);
              }
            }

            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.72,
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
                    padding: const EdgeInsets.fromLTRB(22, 14, 14, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${widget.stop.busNo}번 탑승 정류장 선택 (${tables.length}개)',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(
                            Icons.close,
                            color: AppColors.subInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      style: TextStyle(fontSize: 13.5, color: AppColors.ink),
                      decoration: InputDecoration(
                        hintText: '정류장 이름 검색',
                        hintStyle: TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: AppColors.muted,
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceSubtle,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => setModalState(() => query = v),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  Expanded(
                    child: filteredIndices.isEmpty
                        ? Center(
                            child: Text(
                              '검색 결과가 없어요.',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: filteredIndices.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              indent: 20,
                              endIndent: 20,
                              color: AppColors.lineLight,
                            ),
                            itemBuilder: (_, listIdx) {
                              final realIdx = filteredIndices[listIdx];
                              final item = tables[realIdx];
                              final selected = realIdx == currentIdx;
                              final firstHm = item.times.isNotEmpty
                                  ? item.times.first
                                  : '-';
                              final lastHm = item.times.isNotEmpty
                                  ? item.times.last
                                  : '-';

                              return InkWell(
                                onTap: () => Navigator.pop(ctx, realIdx),
                                child: Container(
                                  color: selected
                                      ? AppColors.primarySoft
                                      : Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 13,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 30,
                                        child: Text(
                                          '${realIdx + 1}.',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: selected
                                                ? AppColors.primary
                                                : AppColors.muted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.stopName,
                                              style: TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: selected
                                                    ? AppColors.primaryDark
                                                    : AppColors.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '첫차 $firstHm ~ 막차 $lastHm · 일 ${item.times.length}회',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.muted,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (selected)
                                        Icon(
                                          Icons.check_circle_rounded,
                                          color: AppColors.primary,
                                          size: 20,
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (pickedIdx != null && mounted) {
      setState(() => _selectedCityStopIdx = pickedIdx);
    }
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final stop = widget.stop;
    final terminal = widget.terminal;
    final operatorLabel = stop.apiCompany.isNotEmpty
        ? '${stop.region} · ${stop.apiCompany}'
        : '${stop.region} · ${stop.busType}';

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.88,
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
            padding: const EdgeInsets.fromLTRB(22, 14, 14, 10),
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
                          Text(
                            operatorLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.subInk,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SoftBadge(
                            text: '${stop.formattedUpdatedAt} 기준',
                            backgroundColor: AppColors.surfaceSubtle,
                            textColor: AppColors.muted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '공식 운행 시간표'.keepAll,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: AppColors.subInk),
                ),
              ],
            ),
          ),

          // 상단 요약 메타
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _metaCol('첫차 · 막차', '${stop.firstBus} ~ ${stop.lastBus}'),
                  Container(width: 1, height: 24, color: AppColors.line),
                  _metaCol('성인 요금', PublicApiService.formatWon(stop.fare)),
                  Container(width: 1, height: 24, color: AppColors.line),
                  _metaCol(
                    '${terminal.code} 예상 소요',
                    '약 ${_effectiveRideMinutes()}분',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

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
                  _segmentTab(1, '귀국 (${terminal.code} → 시내)'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),

          Expanded(
            child: _tabIdx == 0
                ? _buildOutboundCitySection(context, stop)
                : _buildInboundAirportApiTimetable(context, stop, terminal),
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
          padding: const EdgeInsets.symmetric(vertical: 9.5),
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
    final stopsList = stop.apiRouteStops.isNotEmpty
        ? stop.apiRouteStops
        : parsedTables.map((t) => t.stopName).toList();
    final canSelectTime =
        widget.controller != null || widget.onPickStopTime != null;

    final safeStopIdx = parsedTables.isEmpty
        ? 0
        : _selectedCityStopIdx.clamp(0, parsedTables.length - 1);

    final activeTable = parsedTables.isNotEmpty
        ? parsedTables[safeStopIdx]
        : null;
    final highlightedHm = activeTable != null
        ? _resolveHighlightedHmForStop(activeTable.stopName)
        : null;
    final recSlots = activeTable != null
        ? _computeRecommendedSlotsForTimes(activeTable.times)
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
      children: [
        if (activeTable != null) ...[
          // 1. 탑승 정류장 검색/변경 박스 + 좌우 빠른 전환
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.lineLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.place_rounded,
                      size: 17,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '탑승 정류장 (${safeStopIdx + 1} / ${parsedTables.length})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.subInk,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '일 ${activeTable.times.length}회 운행',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: parsedTables.length > 1
                      ? () => _openSearchableStopPicker(
                            parsedTables,
                            safeStopIdx,
                          )
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${safeStopIdx + 1}. ${activeTable.stopName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        if (parsedTables.length > 1) ...[
                          const SizedBox(width: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.search_rounded,
                                size: 15,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '정류장 변경',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 17,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (parsedTables.length > 1) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _adjacentStopBtn(
                        enabled: safeStopIdx > 0,
                        label: safeStopIdx > 0
                            ? '‹ 이전 (${parsedTables[safeStopIdx - 1].stopName})'
                            : '기점 정류장',
                        onTap: () =>
                            setState(() => _selectedCityStopIdx = safeStopIdx - 1),
                      ),
                      const SizedBox(width: 8),
                      _adjacentStopBtn(
                        enabled: safeStopIdx < parsedTables.length - 1,
                        alignEnd: true,
                        label: safeStopIdx < parsedTables.length - 1
                            ? '다음 (${parsedTables[safeStopIdx + 1].stopName}) ›'
                            : '마지막 시내 정류장',
                        onTap: () =>
                            setState(() => _selectedCityStopIdx = safeStopIdx + 1),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 2. 내 항공편 목표 도착 기준 추천 배차 요약 카드
          if (recSlots != null) ...[
            _buildRecommendedBanner(
              stopName: activeTable.stopName,
              recSlots: recSlots,
              highlightedHm: highlightedHm,
              canSelectTime: canSelectTime,
            ),
            const SizedBox(height: 14),
          ],

          // 3. 시간대별 정제 시간표 헤더 + 범례
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '시간대별 출발 시각',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (recSlots?.earlyHm != null)
                    _legendDot(AppColors.green, '여유'),
                  if (recSlots?.recommendedHm != null)
                    _legendDot(AppColors.primary, '권장'),
                  if (highlightedHm != null)
                    _legendDot(AppColors.ink, '선택됨'),
                ],
              ),
            ],
          ),
          if (canSelectTime) ...[
            const SizedBox(height: 4),
            Text(
              '원하는 출발 시각을 누르면 역산 일정(집 출발 · 알림)에 바로 반영됩니다.'.keepAll,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.subInk,
              ),
            ),
          ],
          const SizedBox(height: 10),

          _buildHourlyTimetableGrid(
            times: activeTable.times,
            highlightedHm: highlightedHm,
            recommendedHm: recSlots?.recommendedHm,
            earlyHm: recSlots?.earlyHm,
            onTapTime: canSelectTime
                ? (hm) => _handleTapCityDepartureTime(activeTable.stopName, hm)
                : null,
          ),
          const SizedBox(height: 16),

          // 4. 접이식 전체 경유 정류장 보기
          if (stopsList.isNotEmpty) ...[
            InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: () =>
                  setState(() => _showAllRouteStops = !_showAllRouteStops),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '전체 경유 정류장 순서 보기 (${stopsList.length}개)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Icon(
                      _showAllRouteStops
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppColors.subInk,
                    ),
                  ],
                ),
              ),
            ),
            if (_showAllRouteStops) ...[
              const SizedBox(height: 12),
              _buildRouteStopTimeline(stopsList, parsedTables),
            ],
            const SizedBox(height: 16),
          ],
        ] else ...[
          // 정류장별 세부 시간표 미제공 노선(일부 시외/좌석버스): 첫·막차 및 평균 배차 기반 정제 가이드 + 경유 정류장 선택
          _buildIntervalBasedOutboundGuide(stop, stopsList, parsedTables),
          const SizedBox(height: 16),
        ],

        // 5. 하단 보조 안내 및 운수사 원본 웹페이지 링크 (외부 이탈 최소화)
        _buildSubtleSourceFooter(context, stop),
      ],
    );
  }

  Widget _adjacentStopBtn({
    required bool enabled,
    required String label,
    required VoidCallback onTap,
    bool alignEnd = false,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: enabled ? AppColors.subInk : AppColors.muted,
          ),
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
      ],
    );
  }

  Widget _buildRecommendedBanner({
    required String stopName,
    required _RecommendedSlots recSlots,
    required String? highlightedHm,
    required bool canSelectTime,
  }) {
    final hm = DateFormat('HH:mm');
    if (recSlots.recommendedHm == null) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.amberSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          '목표 공항 도착(${hm.format(recSlots.targetArrival)}) 직전 3시간 이내에 출발하는 배차가 없어요. 전날 막차 또는 심야 공항버스를 함께 확인해 주세요.'
              .keepAll,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.amber,
            height: 1.42,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '목표 공항 도착(${hm.format(recSlots.targetArrival)}) 맞춤 추천 배차',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              if (recSlots.earlyHm != null && recSlots.earlyArrive != null) ...[
                Expanded(
                  child: _recQuickCard(
                    tag: '여유 추천',
                    tagColor: AppColors.green,
                    depHm: recSlots.earlyHm!,
                    arrHm: hm.format(recSlots.earlyArrive!),
                    isSelected: highlightedHm == recSlots.earlyHm,
                    onTap: canSelectTime
                        ? () => _handleTapCityDepartureTime(
                              stopName,
                              recSlots.earlyHm!,
                            )
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _recQuickCard(
                  tag: '권장 마지노선',
                  tagColor: AppColors.primary,
                  depHm: recSlots.recommendedHm!,
                  arrHm: hm.format(recSlots.recommendedArrive!),
                  isSelected: highlightedHm == recSlots.recommendedHm,
                  onTap: canSelectTime
                      ? () => _handleTapCityDepartureTime(
                            stopName,
                            recSlots.recommendedHm!,
                          )
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _recQuickCard({
    required String tag,
    required Color tagColor,
    required String depHm,
    required String arrHm,
    required bool isSelected,
    VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? tagColor : AppColors.lineLight,
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tag,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: tagColor,
                  ),
                ),
                if (isSelected)
                  Icon(Icons.check_circle_rounded, size: 14, color: tagColor),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$depHm 출발',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '$arrHm 공항 도착 예정',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.subInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntervalBasedOutboundGuide(
    TransportStop stop,
    List<String> stopsList,
    List<CityStopTimetable> parsedTables,
  ) {
    final estTimes = _generateEstimatedIntervalTimes(
      stop.firstBus,
      stop.lastBus,
      stop.intervalMin,
    );
    final canSelectTime =
        widget.controller != null || widget.onPickStopTime != null;
    final activeStopName =
        widget.initialStopName ??
        widget.controller?.activePlan?.selectedBoardingStopName ??
        (stopsList.isNotEmpty
            ? stopsList
                .where((s) => !s.contains('인천공항'))
                .firstOrNull ??
                stop.stationName
            : stop.stationName);
    final highlightedHm = _resolveHighlightedHmForStop(activeStopName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '첫차 ${stop.firstBus} ~ 막차 ${stop.lastBus} · 약 ${stop.intervalMin}분 배차 노선'
                    .keepAll,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '이 노선은 정류장별 고정 시각표 대신 공식 첫·막차 및 평균 배차간격(${stop.intervalMin}분) 기준으로 운행 가이드를 표시합니다. 탑승할 경유 정류장이나 예상 시각을 선택해 일정에 반영할 수 있어요.'
                    .keepAll,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.subInk,
                  height: 1.42,
                ),
              ),
            ],
          ),
        ),
        if (estTimes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '배차간격 기준 예상 운행 시간대',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              Text(
                '약 ${stop.intervalMin}분 간격',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildHourlyTimetableGrid(
            times: estTimes,
            highlightedHm: highlightedHm,
            onTapTime: canSelectTime
                ? (hm) => _handleTapCityDepartureTime(activeStopName, hm)
                : null,
          ),
        ],
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '경유 정류장 선택',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            if (stopsList.isNotEmpty)
              Text(
                '총 ${stopsList.length}개 정류소',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (stopsList.isEmpty)
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '운행 구간: ${stop.stationName}'.keepAll,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.subInk,
                height: 1.45,
              ),
            ),
          )
        else
          _buildRouteStopTimeline(stopsList, parsedTables),
      ],
    );
  }

  List<String> _generateEstimatedIntervalTimes(
    String firstHm,
    String lastHm,
    int intervalMin,
  ) {
    final start = _parseHmMinutes(firstHm);
    var end = _parseHmMinutes(lastHm);
    if (start == null || end == null) return [];
    final step = intervalMin.clamp(12, 120);
    if (end < start) end += 24 * 60;
    final out = <String>[];
    for (int m = start; m <= end && out.length < 90; m += step) {
      final hh = ((m ~/ 60) % 24).toString().padLeft(2, '0');
      final mm = (m % 60).toString().padLeft(2, '0');
      out.add('$hh:$mm');
    }
    return out;
  }

  Widget _buildRouteStopTimeline(
    List<String> stopsList,
    List<CityStopTimetable> parsedTables,
  ) {
    final activeStop =
        widget.initialStopName ??
        widget.controller?.activePlan?.selectedBoardingStopName ??
        widget.controller?.schedule?.matchedOfficialStopName;

    return Column(
      children: List.generate(stopsList.length, (idx) {
        final name = stopsList[idx];
        final isAirport = name.contains('인천공항');
        final isLast = idx == stopsList.length - 1;
        final isCurrentStop =
            !isAirport &&
            activeStop != null &&
            TransportStop.isSameOrFuzzyStop(name, activeStop);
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
                          SoftBadge(
                            text: '출발 정거장',
                            backgroundColor: AppColors.primarySoft,
                            textColor: AppColors.primaryDark,
                          )
                        else if (tappable)
                          Text(
                            parsedTables.isNotEmpty ? '시간표 보기' : '출발 지정',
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
    );
  }

  Widget _buildSubtleSourceFooter(BuildContext context, TransportStop stop) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '운수사 및 인천공항공사 공식 시간표를 모바일에 맞게 정제한 정보입니다. 도로 교통 상황 및 운수사 배차 조정에 따라 실제 도착 시각과 차이가 날 수 있습니다.'
                .keepAll,
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.muted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => LinkLauncher.open(
              context,
              stop.officialCityTimetableUrl,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    '${stop.officialCityTimetableLabel} 원본 웹페이지 확인',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.subInk,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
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
    );
  }

  Widget _buildHourlyTimetableGrid({
    required List<String> times,
    String? highlightedHm,
    String? recommendedHm,
    String? earlyHm,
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
                Divider(height: 16, color: AppColors.lineLight),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 50,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '$h시',
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: slotList.map((t) {
                        final isSelected =
                            highlightedHm != null && t == highlightedHm;
                        final isRec =
                            !isSelected &&
                            recommendedHm != null &&
                            t == recommendedHm;
                        final isEarly =
                            !isSelected &&
                            !isRec &&
                            earlyHm != null &&
                            t == earlyHm;

                        Color bgColor = AppColors.surfaceSubtle;
                        Color textColor = AppColors.ink;
                        Border? border;

                        if (isSelected) {
                          bgColor = AppColors.ink;
                          textColor = AppColors.onInk;
                        } else if (isRec) {
                          bgColor = AppColors.primarySoft;
                          textColor = AppColors.primaryDark;
                          border = Border.all(
                            color: AppColors.primary,
                            width: 1.4,
                          );
                        } else if (isEarly) {
                          bgColor = AppColors.greenSoft;
                          textColor = AppColors.green;
                          border = Border.all(
                            color: AppColors.green,
                            width: 1.3,
                          );
                        } else if (onTapTime != null) {
                          bgColor = AppColors.surfaceSubtle;
                          textColor = AppColors.ink;
                        }

                        return InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: onTapTime != null ? () => onTapTime(t) : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(9),
                              border: border,
                            ),
                            child: Text(
                              t,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    (isSelected || isRec || isEarly)
                                        ? FontWeight.w800
                                        : FontWeight.w700,
                                color: textColor,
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
    BuildContext context,
    TransportStop stop,
    AirportTerminal terminal,
  ) {
    final times = _isWeekend
        ? stop.apiWeekendTimesFor(terminal)
        : stop.apiWeekdayTimesFor(terminal);
    final rideLoc = stop.apiRideLocationFor(terminal);

    if (times.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '인천공항 ${terminal.code} 출발 상세 시간표 데이터가 등록되지 않은 노선입니다.\n아래 원본 운행 안내 페이지를 참고해 주세요.'
                  .keepAll,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.subInk,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildSubtleSourceFooter(context, stop),
        ],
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rideLoc.isNotEmpty
                          ? '${terminal.code} 승차 홈: $rideLoc'
                          : '인천공항 ${terminal.code} 출발 공식 시간표',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '일 ${times.length}회 운행',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  _dayTypeChip('평일', !_isWeekend, () {
                    setState(() => _isWeekend = false);
                  }),
                  const SizedBox(width: 6),
                  _dayTypeChip('주말·공휴일', _isWeekend, () {
                    setState(() => _isWeekend = true);
                  }),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
            children: [
              _buildHourlyTimetableGrid(times: times),
              const SizedBox(height: 16),
              _buildSubtleSourceFooter(context, stop),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayTypeChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.ink : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? AppColors.onInk : AppColors.subInk,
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
          style: TextStyle(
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
          style: TextStyle(
            fontSize: 13,
            color: AppColors.ink,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
