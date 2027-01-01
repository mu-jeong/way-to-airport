import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/airline_checkin_service.dart';
import '../services/subway_route_service.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';
import 'bus_timetable_sheet.dart';
import 'subway_timetable_sheet.dart';

/// 항공편 출발 시각·터미널 및 공항버스 탑승 시각·소요시간·도보시간 직접 수정 시트
class ScheduleTimeEditSheet extends StatefulWidget {
  final TripController controller;

  const ScheduleTimeEditSheet({
    super.key,
    required this.controller,
  });

  static Future<void> show(
    BuildContext context, {
    required TripController controller,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => ScheduleTimeEditSheet(controller: controller),
    );
  }

  @override
  State<ScheduleTimeEditSheet> createState() => _ScheduleTimeEditSheetState();
}

class _ScheduleTimeEditSheetState extends State<ScheduleTimeEditSheet> {
  late DateTime _flightDate;
  late TimeOfDay _flightTime;
  late AirportTerminal _terminal;
  late int _bufferMinutes;
  late int _walkMinutes;
  late int _busRideMinutes;
  late int _subwayRideMinutes;
  String? _customBusHm;
  String? _customSubwayHm;
  String? _selectedStopName;
  String? _selectedSubwayStationName;

  bool get _isBusMode =>
      widget.controller.activePlan?.transportMode == TransportMode.bus;

  @override
  void initState() {
    super.initState();
    final plan = widget.controller.activePlan!;
    final dep = plan.flight.departureDateTime;
    _flightDate = DateTime(dep.year, dep.month, dep.day);
    _flightTime = TimeOfDay(hour: dep.hour, minute: dep.minute);
    _terminal = plan.flight.terminal;
    _bufferMinutes = plan.arrivalBufferMinutes;
    _walkMinutes = plan.origin.walkMinutes;
    _busRideMinutes =
        plan.customBusRideMinutes ??
        plan.origin.matchedStop.busRideMinutesFor(_terminal);
    final subEst = SubwayRouteService.instance.estimateRoute(
      departureStation: plan.effectiveSubwayStation,
      terminal: _terminal,
      useArexExpress: plan.useArexExpress,
    );
    _subwayRideMinutes =
        plan.customSubwayRideMinutes ??
        subEst?.totalMinutes ??
        plan.origin.matchedStop.subwayRideMinutesFor(_terminal);
    _customBusHm = plan.customBusBoardingHm;
    _customSubwayHm = plan.customSubwayBoardingHm;
    _selectedStopName = plan.selectedBoardingStopName;
    _selectedSubwayStationName = plan.effectiveSubwayStation;
  }

  TimeOfDay _parseHm(String hm) {
    final parts = hm.split(':');
    final h = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 8) : 8;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  Future<void> _pickFlightDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('ko', 'KR'),
      initialDate: _flightDate,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _flightDate = picked);
    }
  }

  Future<void> _pickFlightTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _flightTime,
      helpText: '변경된 항공기 출발 시각 선택',
    );
    if (picked != null) {
      setState(() => _flightTime = picked);
    }
  }

  void _openInAppTimetablePicker() {
    final plan = widget.controller.activePlan!;
    final draftDep = DateTime(
      _flightDate.year,
      _flightDate.month,
      _flightDate.day,
      _flightTime.hour,
      _flightTime.minute,
    );
    if (!_isBusMode) {
      SubwayTimetableSheet.show(
        context,
        initialStationName:
            _selectedSubwayStationName ?? plan.effectiveSubwayStation,
        terminal: _terminal,
        initialUseArexExpress: plan.useArexExpress,
        flightDeparture: draftDep,
        arrivalBufferMinutes: _bufferMinutes,
        activeBoardingHm: _customSubwayHm,
        onApplySelection: (stationName, useExpress, hmTime) {
          final est = SubwayRouteService.instance.estimateRoute(
            departureStation: stationName,
            terminal: _terminal,
            useArexExpress: useExpress,
          );
          setState(() {
            _selectedSubwayStationName = stationName;
            _customSubwayHm = hmTime;
            if (est != null) {
              _subwayRideMinutes = est.totalMinutes;
            }
          });
        },
      );
      return;
    }
    BusTimetableSheet.show(
      context,
      stop: plan.origin.matchedStop,
      terminal: _terminal,
      flightDeparture: draftDep,
      arrivalBufferMinutes: _bufferMinutes,
      initialStopName:
          _selectedStopName ??
          widget.controller.schedule?.matchedOfficialStopName,
      activeBoardingHm: _customBusHm,
      onPickStopTime: (stopName, hmTime) {
        setState(() {
          _selectedStopName = stopName;
          _customBusHm = hmTime;
        });
      },
      onPickStopOnly: (stopName) {
        setState(() {
          _selectedStopName = stopName;
        });
      },
    );
  }

  Future<void> _saveChanges() async {
    final plan = widget.controller.activePlan!;
    final defaultRide = plan.origin.matchedStop.busRideMinutesFor(_terminal);
    final defaultSubRide =
        SubwayRouteService.instance
            .estimateRoute(
              departureStation:
                  _selectedSubwayStationName ?? plan.effectiveSubwayStation,
              terminal: _terminal,
              useArexExpress: plan.useArexExpress,
            )
            ?.totalMinutes ??
        plan.origin.matchedStop.subwayRideMinutesFor(_terminal);
    final newDep = DateTime(
      _flightDate.year,
      _flightDate.month,
      _flightDate.day,
      _flightTime.hour,
      _flightTime.minute,
    );

    if (_selectedStopName != null &&
        _selectedStopName != plan.selectedBoardingStopName) {
      await widget.controller.updateHomeAndBoardingStop(
        selectedStopName: _selectedStopName,
      );
    }

    if (!_isBusMode &&
        _selectedSubwayStationName != null &&
        _selectedSubwayStationName != plan.selectedSubwayStationName) {
      await widget.controller.confirmAndApplySubwaySchedule(
        stationName: _selectedSubwayStationName,
      );
    }

    await widget.controller.updateScheduleOverrides(
      updatedFlight: plan.flight.copyWith(
        departureDateTime: newDep,
        terminal: _terminal,
      ),
      arrivalBufferMinutes: _bufferMinutes,
      walkMinutes: _walkMinutes,
      customBusBoardingHm: _customBusHm,
      clearCustomBusBoarding: _customBusHm == null,
      customBusRideMinutes:
          _busRideMinutes != defaultRide ? _busRideMinutes : null,
      clearCustomBusRideMinutes: _busRideMinutes == defaultRide,
      customSubwayBoardingHm: _customSubwayHm,
      clearCustomSubwayBoarding: _customSubwayHm == null,
      customSubwayRideMinutes:
          _subwayRideMinutes != defaultSubRide ? _subwayRideMinutes : null,
      clearCustomSubwayRideMinutes: _subwayRideMinutes == defaultSubRide,
      busTimeConfirmed: _customBusHm != null ? true : plan.busTimeConfirmed,
    );

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('변경된 시각에 맞춰 출국 타임라인과 알림을 업데이트했어요.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _pickCustomBusTime() async {
    if (!_isBusMode) {
      final fallbackSubHm = DateFormat('HH:mm').format(
        widget.controller.schedule!.subwayBoarding,
      );
      final picked = await showTimePicker(
        context: context,
        initialTime: _parseHm(_customSubwayHm ?? fallbackSubHm),
        helpText: '전철 · 공항철도 탑승 시각 직접 지정',
      );
      if (picked != null) {
        final hh = picked.hour.toString().padLeft(2, '0');
        final mm = picked.minute.toString().padLeft(2, '0');
        setState(() => _customSubwayHm = '$hh:$mm');
      }
      return;
    }
    final fallbackHm = DateFormat('HH:mm').format(
      widget.controller.schedule!.recommendedBusBoarding,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseHm(_customBusHm ?? fallbackHm),
      helpText: '운수사에서 확인한 실제 버스 탑승 시각 입력',
    );
    if (picked != null) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      setState(() => _customBusHm = '$hh:$mm');
    }
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = widget.controller.activePlan!;
    final stop = plan.origin.matchedStop;
    final airlineInfo = AirlineCheckinService.resolve(plan.flight);
    final dateFmt = DateFormat('M월 d일 (E)', 'ko_KR');
    final flightHm =
        '${_flightTime.hour.toString().padLeft(2, '0')}:${_flightTime.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isBusMode ? '항공편 · 버스 시각 직접 수정' : '항공편 · 전철 시각 직접 수정',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close, color: AppColors.subInk),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 변동 가능성 고지 및 공식 확인 링크
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '항공기 출발 시각과 공항버스 배차는 항공사·운수사 사정에 따라 수시로 변경될 수 있습니다. 공식 홈페이지에서 최신 시각을 확인한 뒤 달라진 부분이 있다면 아래에서 바로 수정해 주세요.'
                          .keepAll,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.subInk,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (airlineInfo != null)
                          _quickLinkChip(
                            context,
                            label: '${airlineInfo.airlineName} 공식 확인',
                            url: airlineInfo.checkinUrl,
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _openInAppTimetablePicker,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.line),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _isBusMode
                                      ? '${stop.busNo}번 공식 시간표에서 선택'
                                      : '${_selectedSubwayStationName ?? plan.effectiveSubwayStation} 시간표 · 경로 보기',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 1. 항공편 시각 및 터미널 수정
              Text(
                '1. 항공편 출발 시각 · 터미널 (${plan.flight.flightId})',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _tapFieldBox(
                      label: '출발일',
                      value: dateFmt.format(_flightDate),
                      onTap: _pickFlightDate,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _tapFieldBox(
                      label: '출발 시각',
                      value: flightHm,
                      onTap: _pickFlightTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _terminalToggle(
                      label: '제1터미널 (T1)',
                      selected: _terminal == AirportTerminal.t1,
                      onTap: () => setState(() {
                        _terminal = AirportTerminal.t1;
                        _busRideMinutes = stop.rideMinT1;
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _terminalToggle(
                      label: '제2터미널 (T2)',
                      selected: _terminal == AirportTerminal.t2,
                      onTap: () => setState(() {
                        _terminal = AirportTerminal.t2;
                        _busRideMinutes = stop.rideMinT2;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 2. 공항버스 또는 전철 탑승 시각 및 소요시간 수정
              Text(
                _isBusMode
                    ? '2. ${stop.busNo}번 공항버스 탑승 시각 · 소요시간'
                    : '2. ${_selectedSubwayStationName ?? plan.effectiveSubwayStation} 전철 탑승 시각 · 소요시간',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isBusMode ? '공항버스 탑승 시각' : '지하철 · 공항철도 탑승 시각',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Builder(
                            builder: (_) {
                              final activeCustom = _isBusMode
                                  ? _customBusHm
                                  : _customSubwayHm;
                              return Text(
                                activeCustom != null
                                    ? '$activeCustom (직접 지정)'
                                    : '권장 역산 시각 자동 적용',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: activeCustom != null
                                      ? AppColors.primaryDark
                                      : AppColors.ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    if ((_isBusMode ? _customBusHm : _customSubwayHm) != null)
                      TextButton(
                        onPressed: () => setState(() {
                          if (_isBusMode) {
                            _customBusHm = null;
                          } else {
                            _customSubwayHm = null;
                          }
                        }),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.subInk,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text(
                          '자동으로 복귀',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    TextButton(
                      onPressed: _pickCustomBusTime,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text(
                        '시각 지정',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              _stepperRow(
                title: _isBusMode ? '버스 예상 소요시간' : '전철 총 소요시간 (환승 포함)',
                valueText:
                    '${_isBusMode ? _busRideMinutes : _subwayRideMinutes}분',
                onMinus: () {
                  if (_isBusMode) {
                    if (_busRideMinutes > 20) {
                      setState(() => _busRideMinutes -= 5);
                    }
                  } else {
                    if (_subwayRideMinutes > 10) {
                      setState(() => _subwayRideMinutes -= 5);
                    }
                  }
                },
                onPlus: () {
                  if (_isBusMode) {
                    if (_busRideMinutes < 240) {
                      setState(() => _busRideMinutes += 5);
                    }
                  } else {
                    if (_subwayRideMinutes < 240) {
                      setState(() => _subwayRideMinutes += 5);
                    }
                  }
                },
              ),
              const SizedBox(height: 8),
              _stepperRow(
                title: _isBusMode ? '정류장까지 도보 시간' : '역까지 도보 시간',
                valueText: '$_walkMinutes분',
                onMinus: () {
                  if (_walkMinutes > 1) setState(() => _walkMinutes--);
                },
                onPlus: () {
                  if (_walkMinutes < 60) setState(() => _walkMinutes++);
                },
              ),
              const SizedBox(height: 8),
              _stepperRow(
                title: '공항 도착 목표 여유시간',
                valueText:
                    '${_bufferMinutes ~/ 60}시간 ${_bufferMinutes % 60 == 0 ? '' : '${_bufferMinutes % 60}분 '}전',
                onMinus: () {
                  if (_bufferMinutes > 90) {
                    setState(() => _bufferMinutes -= 30);
                  }
                },
                onPlus: () {
                  if (_bufferMinutes < 240) {
                    setState(() => _bufferMinutes += 30);
                  }
                },
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _saveChanges,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    '수정 사항 저장 및 일정 재계산',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickLinkChip(
    BuildContext context, {
    required String label,
    required String url,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => LinkLauncher.open(context, url),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.open_in_new_rounded,
              size: 12,
              color: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tapFieldBox({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Icon(
                  Icons.edit_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _terminalToggle({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.primaryDark : AppColors.subInk,
          ),
        ),
      ),
    );
  }

  Widget _stepperRow({
    required String title,
    required String valueText,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          Row(
            children: [
              _miniBtn(Icons.remove, onMinus),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 74),
                child: Text(
                  valueText,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              _miniBtn(Icons.add, onPlus),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: AppColors.ink),
      ),
    );
  }
}
