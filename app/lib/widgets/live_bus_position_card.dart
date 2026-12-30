import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/realtime_bus_location_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';

/// 서울대중교통(bus.go.kr) 실시간 버스 위치 및 출발 정거장 도착 예정(분·남은 정거장) 연동 카드
/// 과도한 트래픽 방지를 위해 페이지 진입 시 1회 및 [새로고침] 클릭 시에만 조회합니다.
class LiveBusPositionCard extends StatefulWidget {
  final TripController controller;

  const LiveBusPositionCard({
    super.key,
    required this.controller,
  });

  @override
  State<LiveBusPositionCard> createState() => _LiveBusPositionCardState();
}

class _LiveBusPositionCardState extends State<LiveBusPositionCard> {
  RealtimeBusSnapshot? _snapshot;
  bool _loading = true;
  String? _lastLoadedBusId;
  String? _lastLoadedStopKey;

  String _effectivePreferredStopKey(TripPlan plan) {
    return (plan.selectedBoardingStopName ??
            widget.controller.schedule?.matchedOfficialStopName ??
            '')
        .trim();
  }

  @override
  void initState() {
    super.initState();
    _loadOnceOnEntry();
  }

  @override
  void didUpdateWidget(covariant LiveBusPositionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final plan = widget.controller.activePlan;
    if (plan == null) return;
    final curBusId = plan.origin.matchedStop.id;
    final curStopKey = _effectivePreferredStopKey(plan);

    if (curBusId != _lastLoadedBusId) {
      _loadOnceOnEntry();
    } else if (curStopKey != _lastLoadedStopKey) {
      _loadOnceOnEntry(stopChangedImmediate: true);
    }
  }

  Future<void> _loadOnceOnEntry({bool stopChangedImmediate = false}) async {
    final plan = widget.controller.activePlan;
    if (plan == null) return;
    final preferredStop = _effectivePreferredStopKey(plan);
    _lastLoadedBusId = plan.origin.matchedStop.id;
    _lastLoadedStopKey = preferredStop;
    setState(() => _loading = true);

    final snap = await RealtimeBusLocationService.instance.fetchLiveStatus(
      stop: plan.origin.matchedStop,
      homeLocationQuery: plan.homeAddress,
      preferredStopName: preferredStop.isEmpty ? null : preferredStop,
      forceManualRefresh: false,
      stopChangedImmediate: stopChangedImmediate,
    );
    if (!mounted) return;
    setState(() {
      _snapshot = snap;
      _loading = false;
    });
  }

  Future<void> _manualRefresh() async {
    final plan = widget.controller.activePlan;
    if (plan == null || _loading) return;
    final preferredStop = _effectivePreferredStopKey(plan);
    _lastLoadedStopKey = preferredStop;
    setState(() => _loading = true);

    final snap = await RealtimeBusLocationService.instance.fetchLiveStatus(
      stop: plan.origin.matchedStop,
      homeLocationQuery: plan.homeAddress,
      preferredStopName: preferredStop.isEmpty ? null : preferredStop,
      forceManualRefresh: true,
    );
    if (!mounted) return;
    setState(() {
      _snapshot = snap;
      _loading = false;
    });

    if (snap.throttledFromCache) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('방금 최신 위치를 확인했어요. 10초 후 다시 새로고침할 수 있어요.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  List<String> _resolveRouteStops(
    TransportStop stop,
    RealtimeBusSnapshot? snap,
  ) {
    if (snap != null && snap.airportBoundStops.isNotEmpty) {
      final list = snap.airportBoundStops
          .map((s) => s.stationName)
          .where((name) => name.isNotEmpty && !name.contains('인천공항'))
          .toList();
      if (list.isNotEmpty) return _dedupOrder(list);
    }
    if (stop.cityStopTimetables.isNotEmpty) {
      final list = stop.cityStopTimetables
          .map((t) => t.stopName)
          .where((name) => name.isNotEmpty && !name.contains('인천공항'))
          .toList();
      if (list.isNotEmpty) return _dedupOrder(list);
    }
    if (stop.apiRouteStops.isNotEmpty) {
      final list = stop.apiRouteStops
          .where((name) => name.isNotEmpty && !name.contains('인천공항'))
          .toList();
      if (list.isNotEmpty) return _dedupOrder(list);
    }
    return _dedupOrder(
      stop.stationName
          .split(RegExp(r'\s*·\s*'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
    );
  }

  List<String> _dedupOrder(List<String> items) {
    final seen = <String>{};
    final out = <String>[];
    for (final s in items) {
      if (seen.add(s)) out.add(s);
    }
    return out;
  }

  Future<void> _openDepartureStopPickerSheet({
    required TransportStop stop,
    required List<String> routeStops,
    required String currentSelectedStop,
  }) async {
    String filterQuery = '';
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final q = filterQuery.trim().toLowerCase();
            final filtered = q.isEmpty
                ? routeStops
                : routeStops
                    .where((s) => s.toLowerCase().contains(q))
                    .toList();

            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.74,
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
                    padding: const EdgeInsets.fromLTRB(22, 16, 14, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${stop.busNo}번 출발 정거장 선택',
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '탑승할 정거장을 선택하면 실시간 도착 예정 시간과 공식 시간표 기준이 함께 바뀝니다.'
                                    .keepAll,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.subInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(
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
                      decoration: InputDecoration(
                        hintText: '정거장 이름 검색',
                        hintStyle: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: AppColors.muted,
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceSubtle,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (val) =>
                          setModalState(() => filterQuery = val),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(
                            child: Text(
                              '일치하는 정거장이 없어요.',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              indent: 20,
                              endIndent: 20,
                              color: AppColors.lineLight,
                            ),
                            itemBuilder: (_, idx) {
                              final name = filtered[idx];
                              final orderIdx = routeStops.indexOf(name) + 1;
                              final isSelected =
                                  name == currentSelectedStop ||
                                  RealtimeBusLocationService.isSameOrFuzzyStop(
                                    name,
                                    currentSelectedStop,
                                  );
                              return InkWell(
                                onTap: () => Navigator.pop(ctx, name),
                                child: Container(
                                  color: isSelected
                                      ? AppColors.primarySoft
                                      : Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 32,
                                        child: Text(
                                          '$orderIdx.',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: isSelected
                                                ? AppColors.primary
                                                : AppColors.muted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          name,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? AppColors.primaryDark
                                                : AppColors.ink,
                                          ),
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          size: 20,
                                          color: AppColors.primary,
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

    if (picked != null && picked.isNotEmpty) {
      _lastLoadedStopKey = picked;
      await widget.controller.updateHomeAndBoardingStop(
        selectedStopName: picked,
        clearCustomBoarding: true,
      );
      await _loadOnceOnEntry(stopChangedImmediate: true);
    }
  }

  /// bus.go.kr/app 스타일의 전체 노선 정거장별 실시간 운행 차량 위치 시트
  void _openFullLiveRouteMapSheet({
    required TransportStop stop,
    required RealtimeBusSnapshot initialSnap,
    required String activeStopName,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _FullLiveRouteBusSheet(
        stop: stop,
        initialSnapshot: initialSnap,
        selectedDepartureStopName: activeStopName,
        homeLocationQuery: widget.controller.activePlan?.homeAddress ?? '',
        onSelectDepartureStop: (pickedStop) async {
          _lastLoadedStopKey = pickedStop;
          await widget.controller.updateHomeAndBoardingStop(
            selectedStopName: pickedStop,
            clearCustomBoarding: true,
          );
          await _loadOnceOnEntry(stopChangedImmediate: true);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.controller.activePlan!;
    final schedule = widget.controller.schedule;
    final stop = plan.origin.matchedStop;
    final snap = _snapshot;
    final routeStops = _resolveRouteStops(stop, snap);
    final preferredStop = _effectivePreferredStopKey(plan);

    final String activeStopName;
    if (snap?.matchedUserStop != null) {
      activeStopName = snap!.matchedUserStop!.stationName;
    } else if (preferredStop.isNotEmpty) {
      final matchedInList = routeStops
          .where(
            (s) => RealtimeBusLocationService.isSameOrFuzzyStop(
              s,
              preferredStop,
            ),
          )
          .firstOrNull;
      activeStopName = matchedInList ?? preferredStop;
    } else {
      activeStopName = routeStops.isNotEmpty ? routeStops.first : stop.stationName;
    }

    final eta = snap?.officialEta;
    final hm = DateFormat('HH:mm');

    return CleanCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: AppColors.green,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${stop.busNo}번 실시간 버스 위치 · 도착 안내',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              SizedBox(
                height: 34,
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _manualRefresh,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    backgroundColor: AppColors.primarySoft,
                    side: BorderSide.none,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: _loading
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text(
                    '새로고침',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 출발 정거장 선택 박스 (노선 내 정거장 선택)
          InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: routeStops.isNotEmpty
                ? () => _openDepartureStopPickerSheet(
                      stop: stop,
                      routeStops: routeStops,
                      currentSelectedStop: activeStopName,
                    )
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: AppColors.lineLight),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                eta != null && eta.arsId.isNotEmpty
                                    ? '출발 정거장 (${eta.arsId})'
                                    : '출발 정거장',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                            if (schedule != null &&
                                plan.transportMode == TransportMode.bus) ...[
                              const SizedBox(width: 6),
                              Text(
                                '· 탑승 예정 ${hm.format(schedule.activeBoardingTime)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryDark,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          activeStopName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (routeStops.length > 1)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '정거장 변경',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (_loading && snap == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            )
          else if (snap != null && snap.noticeMessage != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    snap.noticeMessage!.keepAll,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.subInk,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => LinkLauncher.open(
                        context,
                        stop.officialCityTimetableUrl,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: Text(stop.officialCityTimetableLabel),
                    ),
                  ),
                ],
              ),
            )
          else if (snap != null) ...[
            // 1. 서울대중교통(bus.go.kr) 공식 1·2번째 버스 실시간 도착 예정 패널
            if (eta != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: eta.isServiceEnded
                      ? AppColors.surfaceSubtle
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                  border: eta.isServiceEnded
                      ? null
                      : Border.all(color: AppColors.primary, width: 1.1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _etaRow(
                      orderLabel: '첫 번째 버스',
                      etaText: eta.firstBusEta,
                      plate: eta.firstBusPlate,
                      highlight: !eta.isServiceEnded,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1, color: AppColors.lineLight),
                    ),
                    _etaRow(
                      orderLabel: '두 번째 버스',
                      etaText: eta.secondBusEta,
                      plate: eta.secondBusPlate,
                      highlight: false,
                    ),
                    if (eta.stopFirstTime.isNotEmpty &&
                        eta.stopLastTime.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '이 정거장 공항행 첫차 ${eta.stopFirstTime} · 막차 ${eta.stopLastTime}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.subInk,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            // 2. 접근 중인 공항행 차량의 현재 통과 정거장 표시
            if (snap.approachingBuses.isNotEmpty)
              ...snap.approachingBuses.take(2).map((bus) {
                final away = bus.stopsAwayFromMyStop ?? 0;
                final seatSuffix = bus.seatInfo.isNotEmpty
                    ? ' · 여유 ${bus.seatInfo}'
                    : '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.directions_bus_filled_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            away == 0
                                ? '현재 출발 정거장 정차 중 · ${bus.plateNo}$seatSuffix'
                                : '$away정거장 전 (${bus.currentStopName} ${bus.isAtStop ? '정차' : '통과'} · ${bus.plateNo}$seatSuffix)',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              })
            else if (eta == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    snap.allRunningBuses.isEmpty
                        ? '현재 운행 중인 차량이 없거나 배차 대기 중이에요. (첫차 ${stop.firstBus} ~ 막차 ${stop.lastBus})'
                            .keepAll
                        : '현재 선택한 출발 정거장 이전에 접근 중인 공항행 차량이 없어요. 아래 전체 노선도에서 운행 차량(${snap.allRunningBuses.length}대) 위치를 확인할 수 있습니다.'
                            .keepAll,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.subInk,
                      height: 1.42,
                    ),
                  ),
                ),
              ),

            // 3. bus.go.kr/app 처럼 전체 노선 정거장 위에서 현재 운행 중인 모든 버스 위치를 한눈에 보는 노선도 버튼
            if (snap.allOrderedStops.isNotEmpty) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openFullLiveRouteMapSheet(
                    stop: stop,
                    initialSnap: snap,
                    activeStopName: activeStopName,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.line),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    Icons.route_rounded,
                    size: 17,
                    color: AppColors.primary,
                  ),
                  label: Text(
                    '전체 노선 실시간 버스 위치 보기 (현재 ${snap.allRunningBuses.length}대 운행)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '서울대중교통 실시간 연동 · ${snap.fetchedAtHm} 기준',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const Text(
                  '진입 · 새로고침 시에만 조회',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _etaRow({
    required String orderLabel,
    required String etaText,
    required String plate,
    required bool highlight,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              orderLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.subInk,
              ),
            ),
            if (plate.isNotEmpty)
              Text(
                plate,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        Flexible(
          child: Text(
            etaText,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: highlight ? AppColors.primaryDark : AppColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// 서울대중교통(bus.go.kr/app) 스타일의 실시간 전체 노선 버스 위치 시트
class _FullLiveRouteBusSheet extends StatefulWidget {
  final TransportStop stop;
  final RealtimeBusSnapshot initialSnapshot;
  final String selectedDepartureStopName;
  final String homeLocationQuery;
  final Future<void> Function(String stopName)? onSelectDepartureStop;

  const _FullLiveRouteBusSheet({
    required this.stop,
    required this.initialSnapshot,
    required this.selectedDepartureStopName,
    this.homeLocationQuery = '',
    this.onSelectDepartureStop,
  });

  @override
  State<_FullLiveRouteBusSheet> createState() => _FullLiveRouteBusSheetState();
}

class _FullLiveRouteBusSheetState extends State<_FullLiveRouteBusSheet> {
  late RealtimeBusSnapshot _snap;
  late String _selectedStopName;
  bool _refreshing = false;
  // 0: 인천공항 방면, 1: 시내 방면 (양방향 모두 운행 차량 실시간 표시)
  int _dirTab = 0;

  @override
  void initState() {
    super.initState();
    _snap = widget.initialSnapshot;
    _selectedStopName = widget.selectedDepartureStopName;
  }

  Future<void> _refresh({bool stopChangedImmediate = false}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    final fresh = await RealtimeBusLocationService.instance.fetchLiveStatus(
      stop: widget.stop,
      homeLocationQuery: widget.homeLocationQuery,
      preferredStopName: _selectedStopName,
      forceManualRefresh: !stopChangedImmediate,
      stopChangedImmediate: stopChangedImmediate,
    );
    if (!mounted) return;
    setState(() {
      _snap = fresh;
      _refreshing = false;
    });
  }

  Future<void> _selectStopFromMap(LiveRouteStopNode node) async {
    if (node.stationName.contains('인천공항')) return;
    setState(() => _selectedStopName = node.stationName);
    if (widget.onSelectDepartureStop != null) {
      await widget.onSelectDepartureStop!(node.stationName);
    }
    await _refresh(stopChangedImmediate: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('출발 정거장을 [${node.stationName}]으로 변경했어요.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  (int minSeq, int maxSeq) _resolveDirectionSeqBounds(
    List<LiveRouteStopNode> targetSegment,
    List<LiveRouteStopNode> otherSegment,
  ) {
    if (targetSegment.isEmpty) return (0, -1);
    final minSeq = targetSegment.first.seq;
    var maxSeq = targetSegment.last.seq + 2;
    if (otherSegment.isNotEmpty &&
        otherSegment.first.seq > targetSegment.last.seq) {
      maxSeq = otherSegment.first.seq - 1;
    }
    return (minSeq, maxSeq);
  }

  @override
  Widget build(BuildContext context) {
    final allStops = _snap.allOrderedStops;
    final airportStops = allStops
        .where(
          (s) =>
              s.direction.contains('공항') ||
              s.direction.contains('T1') ||
              s.direction.contains('T2'),
        )
        .toList();
    final cityStops = allStops
        .where(
          (s) =>
              !s.direction.contains('공항') &&
              !s.direction.contains('T1') &&
              !s.direction.contains('T2'),
        )
        .toList();

    final hasTwoDirections = airportStops.isNotEmpty && cityStops.isNotEmpty;
    final activeStops = !hasTwoDirections
        ? allStops
        : (_dirTab == 0 ? airportStops : cityStops);
    final oppositeStops = !hasTwoDirections
        ? const <LiveRouteStopNode>[]
        : (_dirTab == 0 ? cityStops : airportStops);
    final (activeMinSeq, activeMaxSeq) = _resolveDirectionSeqBounds(
      activeStops,
      oppositeStops,
    );

    // 각 정거장( 또는 직전 가상 교차로 구간 )에 위치한 실시간 버스 매핑
    final busesAtStopIndex = <int, List<LiveRunningBus>>{};
    for (final bus in _snap.allRunningBuses) {
      if (bus.sectOrd < activeMinSeq || bus.sectOrd > activeMaxSeq) continue;
      int bestIdx = -1;
      for (int i = 0; i < activeStops.length; i++) {
        if (activeStops[i].seq <= bus.sectOrd) {
          bestIdx = i;
        }
      }
      if (bestIdx >= 0) {
        busesAtStopIndex.putIfAbsent(bestIdx, () => []).add(bus);
      }
    }

    final dirBusCount =
        busesAtStopIndex.values.fold<int>(0, (sum, list) => sum + list.length);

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
              children: [
                Expanded(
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
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${widget.stop.busNo}번',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '전체 ${_snap.allRunningBuses.length}대 실시간 운행 중',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.green,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '실시간 버스 위치 노선도 (${_snap.fetchedAtHm} 기준)',
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _refreshing ? null : _refresh,
                  icon: _refreshing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          color: AppColors.primary,
                        ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: AppColors.subInk),
                ),
              ],
            ),
          ),

          if (hasTwoDirections)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _dirSegment(
                      0,
                      '인천공항 방면 (${_dirTab == 0 ? dirBusCount : _countInRange(airportStops, cityStops)}대)',
                    ),
                    _dirSegment(
                      1,
                      '시내 방면 (${_dirTab == 1 ? dirBusCount : _countInRange(cityStops, airportStops)}대)',
                    ),
                  ],
                ),
              ),
            ),

          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
              itemCount: activeStops.length,
              itemBuilder: (_, idx) {
                final node = activeStops[idx];
                final isAirportOutboundTab = !hasTwoDirections || _dirTab == 0;
                final isMyStop =
                    isAirportOutboundTab &&
                    ((_snap.matchedUserStop != null &&
                            node.seq == _snap.matchedUserStop!.seq) ||
                        node.stationName == _selectedStopName ||
                        RealtimeBusLocationService.isSameOrFuzzyStop(
                          node.stationName,
                          _selectedStopName,
                        ));
                final canPickAsDeparture =
                    isAirportOutboundTab &&
                    !isMyStop &&
                    !node.stationName.contains('인천공항') &&
                    widget.onSelectDepartureStop != null;
                final isLast = idx == activeStops.length - 1;
                final busesHere = busesAtStopIndex[idx] ?? const [];

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 좌측 노선 라인 및 실시간 버스 마커
                      SizedBox(
                        width: 28,
                        child: Column(
                          children: [
                            Container(
                              width: busesHere.isNotEmpty
                                  ? 24
                                  : (isMyStop ? 14 : 10),
                              height: busesHere.isNotEmpty
                                  ? 24
                                  : (isMyStop ? 14 : 10),
                              margin: EdgeInsets.only(
                                top: busesHere.isNotEmpty ? 0 : 5,
                              ),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: busesHere.isNotEmpty
                                    ? AppColors.green
                                    : (isMyStop
                                          ? AppColors.primary
                                          : AppColors.surface),
                                border: Border.all(
                                  color: busesHere.isNotEmpty
                                      ? AppColors.green
                                      : (isMyStop
                                            ? AppColors.primary
                                            : AppColors.muted),
                                  width: 2.2,
                                ),
                              ),
                              child: busesHere.isNotEmpty
                                  ? const Icon(
                                      Icons.directions_bus_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            if (!isLast)
                              Expanded(
                                child: Container(
                                  width: 2,
                                  color: AppColors.line,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: isLast ? 4 : 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      node.stationName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight:
                                            isMyStop || busesHere.isNotEmpty
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                        color: isMyStop
                                            ? AppColors.primaryDark
                                            : AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  if (isMyStop)
                                    const SoftBadge(
                                      text: '내 출발 정거장',
                                      backgroundColor: AppColors.primarySoft,
                                      textColor: AppColors.primaryDark,
                                    )
                                  else if (canPickAsDeparture)
                                    GestureDetector(
                                      onTap: () => _selectStopFromMap(node),
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 2,
                                        ),
                                        child: Text(
                                          '출발 지정',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (node.arsId.isNotEmpty)
                                Text(
                                  '정류소 번호 ${node.arsId}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              if (busesHere.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: busesHere.map((b) {
                                    final seatLabel = b.seatInfo.isNotEmpty
                                        ? ' · ${b.seatInfo}'
                                        : '';
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.greenSoft,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${b.plateNo} · ${b.isAtStop ? '정차 중' : '이동 중'}$seatLabel',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.green,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  int _countInRange(
    List<LiveRouteStopNode> segment,
    List<LiveRouteStopNode> oppositeSegment,
  ) {
    if (segment.isEmpty) return 0;
    final (minSeq, maxSeq) = _resolveDirectionSeqBounds(
      segment,
      oppositeSegment,
    );
    return _snap.allRunningBuses
        .where((b) => b.sectOrd >= minSeq && b.sectOrd <= maxSeq)
        .length;
  }

  Widget _dirSegment(int idx, String label) {
    final active = _dirTab == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _dirTab = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? AppColors.ink : AppColors.subInk,
            ),
          ),
        ),
      ),
    );
  }
}
