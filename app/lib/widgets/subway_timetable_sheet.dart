import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../services/subway_route_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';

/// 수도권 전철 · 공항철도(AREX) 역간 최단시간·환승 분석 및 주간 DB 동기화 열차 시간표 시트
class SubwayTimetableSheet extends StatefulWidget {
  final String initialStationName;
  final AirportTerminal terminal;
  final bool initialUseArexExpress;
  final TripController? controller;
  final DateTime? flightDeparture;
  final int? arrivalBufferMinutes;
  final String? activeBoardingHm;
  final void Function(String stationName, bool useExpress, String? hmTime)?
  onApplySelection;

  const SubwayTimetableSheet({
    super.key,
    required this.initialStationName,
    required this.terminal,
    this.initialUseArexExpress = false,
    this.controller,
    this.flightDeparture,
    this.arrivalBufferMinutes,
    this.activeBoardingHm,
    this.onApplySelection,
  });

  static Future<void> show(
    BuildContext context, {
    required String initialStationName,
    required AirportTerminal terminal,
    bool initialUseArexExpress = false,
    TripController? controller,
    DateTime? flightDeparture,
    int? arrivalBufferMinutes,
    String? activeBoardingHm,
    void Function(String stationName, bool useExpress, String? hmTime)?
    onApplySelection,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => SubwayTimetableSheet(
        initialStationName: initialStationName,
        terminal: terminal,
        initialUseArexExpress: initialUseArexExpress,
        controller: controller,
        flightDeparture: flightDeparture,
        arrivalBufferMinutes: arrivalBufferMinutes,
        activeBoardingHm: activeBoardingHm,
        onApplySelection: onApplySelection,
      ),
    );
  }

  @override
  State<SubwayTimetableSheet> createState() => _SubwayTimetableSheetState();
}

class _SubwayRecommendedSlots {
  final String? earlyHm;
  final DateTime? earlyArrive;
  final String? recommendedHm;
  final DateTime? recommendedArrive;

  const _SubwayRecommendedSlots({
    this.earlyHm,
    this.earlyArrive,
    this.recommendedHm,
    this.recommendedArrive,
  });
}

class _SubwayTimetableSheetState extends State<SubwayTimetableSheet> {
  late String _stationName;
  late bool _useArexExpress;
  late bool _isWeekend;

  @override
  void initState() {
    super.initState();
    _stationName = SubwayRouteService.formatDisplayName(
      widget.initialStationName,
    );
    _useArexExpress = widget.initialUseArexExpress;
    final dep =
        widget.flightDeparture ??
        widget.controller?.activePlan?.flight.departureDateTime;
    _isWeekend =
        dep != null &&
        (dep.weekday == DateTime.saturday || dep.weekday == DateTime.sunday);
  }

  DateTime? get _effectiveFlightDep =>
      widget.flightDeparture ??
      widget.controller?.activePlan?.flight.departureDateTime;

  int get _effectiveBufferMin =>
      widget.arrivalBufferMinutes ??
      widget.controller?.activePlan?.arrivalBufferMinutes ??
      180;

  Color _parseHexColor(String hex) {
    final clean = hex.replaceFirst('#', '');
    final val = int.tryParse('FF$clean', radix: 16);
    return val != null ? Color(val) : AppColors.primary;
  }

  int? _parseHmMinutes(String hm) {
    final parts = hm.trim().split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  _SubwayRecommendedSlots? _computeRecommendedForTable({
    required List<String> times,
    required int totalRideMinutes,
    required bool isExpressTable,
  }) {
    final dep = _effectiveFlightDep;
    if (dep == null || times.isEmpty) return null;

    final targetArrival = dep.subtract(Duration(minutes: _effectiveBufferMin));
    final cutoff = targetArrival.subtract(Duration(minutes: totalRideMinutes));

    final candidates = <({String hm, DateTime dt})>[];
    for (final offset in const [-1, 0]) {
      final base = DateTime(
        cutoff.year,
        cutoff.month,
        cutoff.day,
      ).add(Duration(days: offset));
      for (final hmStr in times) {
        final m = _parseHmMinutes(hmStr);
        if (m == null) continue;
        candidates.add((hm: hmStr, dt: base.add(Duration(minutes: m))));
      }
    }
    candidates.sort((a, b) => a.dt.compareTo(b.dt));

    int bestIdx = -1;
    for (int i = 0; i < candidates.length; i++) {
      if (!candidates[i].dt.isAfter(cutoff)) {
        bestIdx = i;
      }
    }
    if (bestIdx < 0 ||
        cutoff.difference(candidates[bestIdx].dt).inMinutes > 150) {
      return null;
    }

    final rec = candidates[bestIdx];
    final stepBack = isExpressTable ? 1 : 2;
    final early = bestIdx >= stepBack
        ? candidates[bestIdx - stepBack]
        : (bestIdx >= 1 ? candidates[bestIdx - 1] : null);

    return _SubwayRecommendedSlots(
      earlyHm: early?.hm,
      earlyArrive: early?.dt.add(Duration(minutes: totalRideMinutes)),
      recommendedHm: rec.hm,
      recommendedArrive: rec.dt.add(Duration(minutes: totalRideMinutes)),
    );
  }

  Future<void> _openStationSearchPicker() async {
    String query = '';
    String category = '전체';
    final picked = await showModalBottomSheet<SubwayStationInfo>(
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
            final list = SubwayRouteService.instance.searchStations(
              query: query,
              categoryFilter: category,
            );
            final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SizedBox(
                height:
                    MediaQuery.sizeOf(ctx).height *
                    (bottomInset > 0 ? 0.85 : 0.76),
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
                            '출발 지하철역 선택',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: Icon(Icons.close, color: AppColors.subInk),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        autofocus: false,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(fontSize: 13.5, color: AppColors.ink),
                        decoration: InputDecoration(
                          hintText: '역 이름(잠실, 강남, 홍대입구, 판교, 계양 등) 검색',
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
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: SubwayRouteService.categoryFilters.map((cat) {
                          final sel = category == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: GestureDetector(
                              onTap: () => setModalState(() => category = cat),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: sel
                                      ? AppColors.ink
                                      : AppColors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  cat,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: sel
                                        ? AppColors.onInk
                                        : AppColors.subInk,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    Expanded(
                      child: list.isEmpty
                          ? Center(
                              child: Text(
                                '일치하는 지하철역이 없어요.',
                                style: TextStyle(color: AppColors.muted),
                              ),
                            )
                          : ListView.separated(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                indent: 20,
                                endIndent: 20,
                                color: AppColors.lineLight,
                              ),
                              itemBuilder: (_, i) {
                                final st = list[i];
                                final isCur =
                                    SubwayRouteService.canonicalStationName(
                                      _stationName,
                                    ) ==
                                    st.stationName;
                                return InkWell(
                                  onTap: () {
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    Navigator.pop(ctx, st);
                                  },
                                  child: Container(
                                    color: isCur
                                        ? AppColors.primarySoft
                                        : Colors.transparent,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                st.displayName,
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: isCur
                                                      ? FontWeight.w800
                                                      : FontWeight.w700,
                                                  color: isCur
                                                      ? AppColors.primaryDark
                                                      : AppColors.ink,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                st.lineNames.join(' · '),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.subInk,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          isCur
                                              ? Icons.check_circle_rounded
                                              : Icons.chevron_right_rounded,
                                          size: 20,
                                          color: isCur
                                              ? AppColors.primary
                                              : AppColors.muted,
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
              ),
            );
          },
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _stationName = picked.displayName;
        if (!picked.hasArexExpress && _stationName != '서울역') {
          _useArexExpress = false;
        }
      });
    }
  }

  Future<void> _applyToPlan({String? customHm}) async {
    if (widget.onApplySelection != null) {
      widget.onApplySelection!(_stationName, _useArexExpress, customHm);
      Navigator.pop(context);
      return;
    }

    if (widget.controller != null && widget.controller!.activePlan != null) {
      await widget.controller!.confirmAndApplySubwaySchedule(
        stationName: _stationName,
        useArexExpress: _useArexExpress,
        customBoardingHm: customHm,
        clearCustomBoarding: customHm == null,
      );
      if (mounted) {
        Navigator.pop(context);
        final detail = customHm != null
            ? '$_stationName $customHm 출발 열차'
            : '$_stationName 지하철 · 공항철도 경로';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$detail를 출국 일정에 반영했어요.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final targetArrival = _effectiveFlightDep?.subtract(
      Duration(minutes: _effectiveBufferMin),
    );
    final estimate = SubwayRouteService.instance.estimateRoute(
      departureStation: _stationName,
      terminal: widget.terminal,
      useArexExpress: _useArexExpress,
      targetArrivalTime: targetArrival,
    );

    final canToggleSeoulExpress =
        SubwayRouteService.canonicalStationName(_stationName) == '서울역' ||
        (estimate?.legs.any((l) => l.fromStation == '서울역') ?? false);

    final activeTable =
        estimate?.departureTimetable ?? estimate?.arexLegTimetable;
    final isDirectDepartureTable = estimate?.departureTimetable != null;
    final displayTimes = activeTable == null
        ? const <String>[]
        : (_isWeekend && activeTable.weekendTimes.isNotEmpty
              ? activeTable.weekendTimes
              : activeTable.weekdayTimes);

    final recSlots =
        (isDirectDepartureTable && estimate != null && activeTable != null)
        ? _computeRecommendedForTable(
            times: displayTimes,
            totalRideMinutes: estimate.totalMinutes,
            isExpressTable:
                activeTable.isExpress && activeTable.lineName.contains('공항'),
          )
        : null;

    final hm = DateFormat('HH:mm');

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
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
                          SoftBadge(
                            text:
                                'DB ${estimate?.timetableUpdatedAt ?? SubwayRouteService.instance.formattedUpdatedAt} 기준',
                            backgroundColor: AppColors.surfaceSubtle,
                            textColor: AppColors.muted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '$_stationName → 인천공항 ${widget.terminal.code}역',
                        style: TextStyle(
                          fontSize: 19,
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

          if (estimate != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _metaCol('총 예상 소요', '약 ${estimate.totalMinutes}분'),
                    Container(width: 1, height: 24, color: AppColors.line),
                    _metaCol(
                      '주행 · 환승',
                      '${estimate.inVehicleMinutes}분 · ${estimate.transferMinutes}분',
                    ),
                    Container(width: 1, height: 24, color: AppColors.line),
                    _metaCol(
                      '예상 운임',
                      PublicApiService.formatWon(estimate.estimatedFare),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          const Divider(height: 1),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
              children: [
                // 출발역 변경 박스
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _openStationSearchPicker,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.train_rounded,
                          size: 19,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            '출발역: $_stationName',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Text(
                          '출발역 변경',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 17,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),

                if (canToggleSeoulExpress) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        _toggleTab(
                          selected: !_useArexExpress,
                          title: '공항철도 일반열차',
                          onTap: () => setState(() => _useArexExpress = false),
                        ),
                        _toggleTab(
                          selected: _useArexExpress,
                          title: '서울역 직통열차 (무정차)',
                          onTap: () => setState(() => _useArexExpress = true),
                        ),
                      ],
                    ),
                  ),
                ],

                if (estimate != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '역간 주행 · 환승 세부산출',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            SoftBadge(
                              text: estimate.transferCount == 0
                                  ? '무환승'
                                  : '환승 ${estimate.transferCount}회',
                              backgroundColor: AppColors.primarySoft,
                              textColor: AppColors.primaryDark,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          estimate.breakdownSummary.keepAll,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.subInk,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...List.generate(estimate.legs.length, (i) {
                          final leg = estimate.legs[i];
                          final lineColor = _parseHexColor(leg.lineColorHex);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (i > 0 && leg.transferSubtotal > 0)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 10,
                                    top: 6,
                                    bottom: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.transfer_within_a_station_rounded,
                                        size: 15,
                                        color: AppColors.amber,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${leg.fromDisplay} 환승 · 통로 보행 ${leg.transferWalkMinutes}분 + ${leg.lineName} 평균 대기 ${leg.transferWaitMinutes}분',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.subInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: lineColor,
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                    child: Text(
                                      leg.lineName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${leg.fromDisplay} → ${leg.toDisplay}',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${leg.stopCount}개 역 · ${leg.rideMinutes}분',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.subInk,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _applyToPlan(),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: Text(
                            '$_stationName 경로로 일정 적용',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => LinkLauncher.open(
                          context,
                          SubwayRouteService.buildTransitCheckUrl(
                            departureStation: _stationName,
                            terminal: widget.terminal,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.subInk,
                          side: BorderSide(color: AppColors.line),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 15),
                        label: const Text(
                          '실시간 확인',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                if (activeTable != null && displayTimes.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isDirectDepartureTable
                                  ? '${SubwayRouteService.formatDisplayName(activeTable.stationName)} ${activeTable.lineName} 출발 시간표'
                                  : '환승 ${SubwayRouteService.formatDisplayName(activeTable.stationName)} 공항철도 출발 시간표',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isDirectDepartureTable
                                  ? '시각을 누르면 해당 열차 출발 시각이 일정에 바로 적용됩니다.'
                                  : '공항철도 환승역의 공항 방면 열차 출발 시각 참고표입니다.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _dayPill('평일', !_isWeekend, () {
                              setState(() => _isWeekend = false);
                            }),
                            _dayPill('주말', _isWeekend, () {
                              setState(() => _isWeekend = true);
                            }),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (recSlots != null &&
                      (recSlots.recommendedHm != null ||
                          recSlots.earlyHm != null)) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          if (recSlots.earlyHm != null)
                            _recChip(
                              badge: '여유 추천',
                              hmText: recSlots.earlyHm!,
                              arriveText: recSlots.earlyArrive != null
                                  ? '${hm.format(recSlots.earlyArrive!)} 도착'
                                  : '',
                              color: AppColors.green,
                              onTap: () =>
                                  _applyToPlan(customHm: recSlots.earlyHm),
                            ),
                          if (recSlots.recommendedHm != null)
                            _recChip(
                              badge: '권장 마지노선',
                              hmText: recSlots.recommendedHm!,
                              arriveText: recSlots.recommendedArrive != null
                                  ? '${hm.format(recSlots.recommendedArrive!)} 도착'
                                  : '',
                              color: AppColors.primary,
                              onTap: () => _applyToPlan(
                                customHm: recSlots.recommendedHm,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: displayTimes.map((tHm) {
                      final isRec = recSlots?.recommendedHm == tHm;
                      final isEarly = recSlots?.earlyHm == tHm;
                      final isActive =
                          isDirectDepartureTable &&
                          widget.activeBoardingHm == tHm;
                      Color bg = AppColors.surfaceSubtle;
                      Color fg = AppColors.ink;
                      Border? border;
                      if (isActive || isRec) {
                        bg = AppColors.primarySoft;
                        fg = AppColors.primaryDark;
                        border = Border.all(
                          color: AppColors.primary,
                          width: 1.4,
                        );
                      } else if (isEarly) {
                        bg = AppColors.greenSoft;
                        fg = AppColors.green;
                        border = Border.all(color: AppColors.green, width: 1.2);
                      }
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: isDirectDepartureTable
                            ? () => _applyToPlan(customHm: tHm)
                            : null,
                        child: Container(
                          width: 66,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(10),
                            border: border,
                          ),
                          child: Text(
                            tHm,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: (isActive || isRec || isEarly)
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: fg,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaCol(String label, String val) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          val,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _toggleTab({
    required bool selected,
    required String title,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.ink : AppColors.subInk,
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayPill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? AppColors.ink : AppColors.muted,
          ),
        ),
      ),
    );
  }

  Widget _recChip({
    required String badge,
    required String hmText,
    required String arriveText,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              badge,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$hmText 출발',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (arriveText.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(
                '($arriveText)',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.subInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
