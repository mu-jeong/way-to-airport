import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/airline_checkin_service.dart';
import '../services/checklist_template_service.dart';
import '../services/public_api_service.dart';
import '../services/reverse_timeline_engine.dart';
import '../services/subway_route_service.dart';
import '../theme/app_theme.dart';
import '../widgets/all_buses_browser_sheet.dart';
import '../widgets/bus_timetable_sheet.dart';
import '../widgets/subway_timetable_sheet.dart';

class OnboardingWizardScreen extends StatefulWidget {
  final TripController controller;
  final VoidCallback? onCancelEdit;

  const OnboardingWizardScreen({
    super.key,
    required this.controller,
    this.onCancelEdit,
  });

  @override
  State<OnboardingWizardScreen> createState() => _OnboardingWizardScreenState();
}

class _OnboardingWizardScreenState extends State<OnboardingWizardScreen> {
  int _step = 0;

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  AirportTerminal _terminal = AirportTerminal.t1;
  final TextEditingController _flightCodeCtrl = TextEditingController();
  final TextEditingController _destinationCtrl = TextEditingController();
  String _airline = '국제선 항공편';
  String _checkinCounter = '공항 전광판 확인';
  String _gate = '-';
  bool _searchingFlight = false;
  List<FlightInfo> _apiFlightMatches = [];
  String? _flightSearchMessage;

  static const List<String> _regions = ['전체', '서울', '경기', '인천', '심야', '지방'];
  String _regionFilter = '전체';
  String _subwayCategoryFilter = '전체';
  final TextEditingController _originSearchCtrl = TextEditingController();
  final TextEditingController _subwaySearchCtrl = TextEditingController();
  final TextEditingController _walkMinutesCtrl = TextEditingController();
  final FocusNode _walkMinutesFocus = FocusNode();
  final GlobalKey _departureStopSectionKey = GlobalKey();
  final GlobalKey _walkTimeSectionKey = GlobalKey();
  List<OriginLocation> _allOrigins = [];
  List<OriginLocation> _originResults = [];
  List<SubwayStationInfo> _subwayResults = [];
  OriginLocation? _selectedOrigin;
  int _totalAvailableBuses = 0;
  int? _customWalkMinutes;
  int _bufferMinutes = 180;
  TransportMode _transportMode = TransportMode.bus;
  bool _searchingOrigin = false;
  String? _customBusBoardingHm;
  String? _selectedBoardingStopName;
  String? _selectedSubwayStationName;
  bool _useArexExpress = false;
  String? _customSubwayBoardingHm;

  String _countryTag = '일본';
  String _companionTag = '혼자';
  bool _userManuallyPickedCountry = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.controller.activePlan;
    if (existing != null) {
      final dep = existing.flight.departureDateTime;
      _selectedDate = DateTime(dep.year, dep.month, dep.day);
      _selectedTime = TimeOfDay(hour: dep.hour, minute: dep.minute);
      _terminal = existing.flight.terminal;
      if (existing.flight.flightId != '직접입력') {
        _flightCodeCtrl.text = existing.flight.flightId;
      }
      if (existing.flight.destination != '국제선 출국') {
        _destinationCtrl.text = existing.flight.destination;
      }
      _airline = existing.flight.airline;
      _checkinCounter = existing.flight.checkinCounter;
      _gate = existing.flight.gate;
      _selectedOrigin = existing.origin;
      _customWalkMinutes = existing.origin.walkMinutes;
      _walkMinutesCtrl.text = '${existing.origin.walkMinutes}';
      _bufferMinutes = existing.arrivalBufferMinutes;
      _transportMode = existing.transportMode;
      _customBusBoardingHm = existing.customBusBoardingHm;
      _selectedBoardingStopName = existing.selectedBoardingStopName;
      _selectedSubwayStationName =
          existing.selectedSubwayStationName ??
          (existing.transportMode == TransportMode.subway
              ? existing.effectiveSubwayStation
              : null);
      _useArexExpress = existing.useArexExpress;
      _customSubwayBoardingHm = existing.customSubwayBoardingHm;
      _countryTag = existing.countryTag;
      _companionTag = existing.companionTag;
      _userManuallyPickedCountry = true;
    } else {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      _selectedDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
      _selectedTime = const TimeOfDay(hour: 13, minute: 30);
    }
    _loadInitialBuses();
  }

  Future<void> _loadInitialBuses() async {
    await SubwayRouteService.instance.initialize(syncRemote: true);
    final all = await widget.controller.apiService.getAllAirportBuses();
    final allOrig = await widget.controller.apiService.searchOrigins(
      query: '',
      regionFilter: '전체',
    );
    final origins = await widget.controller.apiService.searchOrigins(
      query: '',
      regionFilter: _regionFilter,
    );
    final subStations = SubwayRouteService.instance.searchStations(
      query: _subwaySearchCtrl.text,
      categoryFilter: _subwayCategoryFilter,
    );
    if (!mounted) return;
    setState(() {
      _totalAvailableBuses = all.length;
      _allOrigins = allOrig;
      _originResults = origins;
      _subwayResults = subStations;
    });
  }

  List<String> _availableStopsFor(TransportStop stop) {
    List<String> raw;
    if (stop.cityStopTimetables.isNotEmpty) {
      raw = stop.cityStopTimetables
          .map((t) => t.stopName.trim())
          .where((s) => s.isNotEmpty && !s.contains('인천공항'))
          .toList();
    } else if (stop.apiRouteStops.isNotEmpty) {
      raw = stop.apiRouteStops
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty && !s.contains('인천공항'))
          .toList();
    } else {
      final cleaned = stop.stationName
          .replaceAll(RegExp(r'^\[[^\]]+\]\s*'), '')
          .replaceAll(RegExp(r'\s*→\s*인천공항.*$'), '')
          .replaceAll(
            RegExp('\\s+\\(${RegExp.escape(stop.busNo)}\\)\\s*\$'),
            '',
          )
          .trim();
      raw = cleaned
          .split(RegExp(r'\s*[·/]\s*'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty && !s.contains('인천공항'))
          .toList();
      if (raw.isEmpty && cleaned.isNotEmpty) {
        raw = [cleaned];
      }
    }

    final unique = <String>[];
    final seen = <String>{};
    for (final s in raw) {
      if (seen.add(s)) unique.add(s);
    }
    if (_selectedBoardingStopName != null &&
        _selectedBoardingStopName!.trim().isNotEmpty) {
      final sel = _selectedBoardingStopName!.trim();
      final hasMatch = unique.any(
        (s) => s == sel || TransportStop.isSameOrFuzzyStop(s, sel),
      );
      if (!hasMatch && !sel.contains('인천공항')) {
        unique.insert(0, sel);
      }
    }
    return unique;
  }

  String? _resolveSelectedStopInList(
    List<String> uniqueStops,
    String? rawSelected,
  ) {
    if (rawSelected == null || rawSelected.trim().isEmpty) return null;
    final trimmed = rawSelected.trim();
    if (uniqueStops.contains(trimmed)) return trimmed;
    return uniqueStops
        .where((s) => TransportStop.isSameOrFuzzyStop(s, trimmed))
        .firstOrNull;
  }

  bool get _hasValidDepartureStopSelection {
    if (_transportMode == TransportMode.bus) {
      if (_selectedOrigin == null) return false;
      final stops = _availableStopsFor(_selectedOrigin!.matchedStop);
      if (stops.isEmpty) return true;
      return _resolveSelectedStopInList(stops, _selectedBoardingStopName) !=
          null;
    } else {
      return _selectedSubwayStationName != null &&
          _selectedSubwayStationName!.trim().isNotEmpty;
    }
  }

  bool get _hasValidWalkMinutes =>
      _customWalkMinutes != null && _customWalkMinutes! >= 1;

  bool get _isStep2Complete =>
      _hasValidDepartureStopSelection && _hasValidWalkMinutes;

  @override
  void dispose() {
    _flightCodeCtrl.dispose();
    _destinationCtrl.dispose();
    _originSearchCtrl.dispose();
    _subwaySearchCtrl.dispose();
    _walkMinutesCtrl.dispose();
    _walkMinutesFocus.dispose();
    super.dispose();
  }

  DateTime get _combinedDeparture => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  FlightInfo get _draftFlight {
    final rawCode = _flightCodeCtrl.text.trim().toUpperCase();
    final rawDest = _destinationCtrl.text.trim();
    final guessedAirline = AirlineCheckinService.guessAirlineNameFromCode(
      rawCode,
    );
    final effectiveAirline =
        (_airline == '국제선 항공편' && guessedAirline != null)
            ? guessedAirline
            : _airline;

    return FlightInfo(
      flightId: rawCode.isEmpty ? '직접입력' : rawCode,
      airline: effectiveAirline,
      destination: rawDest.isEmpty ? '국제선 출국' : rawDest,
      departureDateTime: _combinedDeparture,
      terminal: _terminal,
      checkinCounter: _checkinCounter,
      gate: _gate,
    );
  }

  Future<void> _lookupFlightCode() async {
    final code = _flightCodeCtrl.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _searchingFlight = true;
      _flightSearchMessage = null;
      _apiFlightMatches = [];
    });

    final result = await widget.controller.apiService.searchFlightsByCode(
      flightCode: code,
      departureDate: _selectedDate,
    );

    if (!mounted) return;
    setState(() {
      _searchingFlight = false;
      _apiFlightMatches = result.flights;
      _flightSearchMessage = result.errorMessage;

      if (result.flights.length == 1) {
        _applyMatchedFlight(result.flights.first);
      }
    });
  }

  String? _inferCountryTagFromDestination(String rawDest) {
    final d = rawDest.trim().toUpperCase();
    if (d.isEmpty) return null;

    const jpTokens = [
      '도쿄', '나리타', '하네다', '오사카', '간사이', '후쿠오카', '삿포로', '치토세',
      '오키나와', '나하', '나고야', '교토', '고베', '마쓰야마', '다카마쓰', '가고시마',
      '구마모토', '시즈오카', '히로시마', '센다이', '요나고', '일본',
      'NRT', 'HND', 'KIX', 'FUK', 'CTS', 'OKA', 'NGO',
    ];
    if (jpTokens.any(d.contains)) return '일본';

    const seaTokens = [
      '다낭', '하노이', '호치민', '나트랑', '냐짱', '푸꾸옥', '달랏', '베트남',
      '방콕', '수완나품', '돈므앙', '치앙마이', '푸켓', '푸껫', '태국',
      '싱가포르', '창이', '발리', '덴파사르', '자카르타', '인도네시아',
      '마닐라', '세부', '보홀', '클락', '보라카이', '칼리보', '필리핀',
      '코타키나발루', '쿠알라룸푸르', '말레이시아', '비엔티안', '라오스', '프놈펜', '시엠립',
      'DAD', 'HAN', 'SGN', 'CXR', 'PQC', 'BKK', 'DMK', 'CNX', 'HKT',
      'SIN', 'DPS', 'CGK', 'MNL', 'CEB', 'CRK', 'BKI', 'KUL',
    ];
    if (seaTokens.any(d.contains)) return '동남아';

    const usTokens = [
      '로스앤젤레스', '뉴욕', '샌프란시스코', '시애틀', '라스베이거스', '애틀랜타',
      '달라스', '댈러스', '워싱턴', '보스턴', '시카고', '디트로이트', '미네아폴리스',
      '호놀룰루', '하와이', '괌', '사이판', '밴쿠버', '토론토', '칸쿤', '미국', '캐나다',
      'LAX', 'JFK', 'EWR', 'SFO', 'SEA', 'LAS', 'ATL', 'DFW', 'IAD',
      'BOS', 'ORD', 'HNL', 'GUM', 'SPN', 'YVR', 'YYZ',
    ];
    if (usTokens.any(d.contains)) return '미주';

    const euTokens = [
      '파리', '런던', '히드로', '프랑크푸르트', '뮌헨', '로마', '밀라노', '베네치아',
      '바르셀로나', '마드리드', '암스테르담', '취리히', '빈', '비엔나', '프라하',
      '부다페스트', '이스탄불', '헬싱키', '리스본', '바르샤바', ' 자그레브', '유럽', '영국',
      'CDG', 'LHR', 'FRA', 'MUC', 'FCO', 'MXP', 'BCN', 'MAD', 'AMS',
      'ZRH', 'VIE', 'PRG', 'BUD', 'IST', 'HEL', 'WAW',
    ];
    if (euTokens.any(d.contains)) return '유럽';

    const cnTokens = [
      '타이베이', '타오위안', '송산', '가오슝', '타이중', '대만', '홍콩', '마카오',
      '상하이', '푸동', '홍차오', '베이징', '칭다오', '광저우', '선전', '청두',
      '항저우', '다롄', '하얼빈', '선양', '장가계', '옌지', '중국',
      'TPE', 'TSA', 'KHH', 'HKG', 'MFM', 'PVG', 'SHA', 'PEK', 'PKX', 'TAO', 'CAN',
    ];
    if (cnTokens.any(d.contains)) return '중화권';

    return null;
  }

  void _applyMatchedFlight(FlightInfo info) {
    final inferredCountry = _inferCountryTagFromDestination(info.destination);
    setState(() {
      _flightCodeCtrl.text = info.flightId;
      _destinationCtrl.text = info.destination;
      _terminal = info.terminal;
      _airline = info.airline;
      _checkinCounter = info.checkinCounter;
      _gate = info.gate;
      if (inferredCountry != null) {
        _countryTag = inferredCountry;
      }
      _selectedTime = TimeOfDay(
        hour: info.departureDateTime.hour,
        minute: info.departureDateTime.minute,
      );
      _flightSearchMessage =
          '${info.flightId} (${info.airline}) · ${info.destination}\n인천공항 ${info.terminal.code} ${DateFormat('HH:mm').format(info.departureDateTime)} 출발 정보가 반영되었어요.';
    });
  }

  Future<void> _searchOrigins([String? queryOverride]) async {
    final q = queryOverride ?? _originSearchCtrl.text;
    setState(() => _searchingOrigin = true);
    final list = await widget.controller.apiService.searchOrigins(
      query: q,
      regionFilter: _regionFilter,
    );
    if (!mounted) return;
    setState(() {
      _searchingOrigin = false;
      _originResults = list;
    });
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _scrollToSection(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = key.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: 0.15,
        );
      }
    });
  }

  void _handleOriginRouteSelected(OriginLocation picked) {
    _dismissKeyboard();
    setState(() {
      if (_selectedOrigin?.matchedStop.id != picked.matchedStop.id) {
        _customBusBoardingHm = null;
        _selectedBoardingStopName = null;
      }
      _selectedOrigin = picked;
    });

    if (_transportMode == TransportMode.bus) {
      _scrollToSection(_departureStopSectionKey);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _openDepartureStopPickerSheet();
      });
    } else {
      _scrollToSection(_walkTimeSectionKey);
    }
  }

  Future<void> _openDepartureStopPickerSheet() async {
    _dismissKeyboard();
    final origin = _selectedOrigin;
    if (origin == null || _transportMode != TransportMode.bus) return;

    final stop = origin.matchedStop;
    final uniqueStops = _availableStopsFor(stop);
    if (uniqueStops.isEmpty) return;

    final currentResolved = _resolveSelectedStopInList(
      uniqueStops,
      _selectedBoardingStopName,
    );

    CityStopTimetable? findTimetableFor(String stopName) {
      final exact = stop.cityStopTimetables
          .where((t) => t.stopName.trim() == stopName)
          .firstOrNull;
      if (exact != null) return exact;
      return stop.cityStopTimetables
          .where((t) => TransportStop.isSameOrFuzzyStop(t.stopName, stopName))
          .firstOrNull;
    }

    String query = '';
    final result = await showModalBottomSheet<({String? stopName})>(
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
            for (int i = 0; i < uniqueStops.length; i++) {
              if (q.isEmpty || uniqueStops[i].toLowerCase().contains(q)) {
                filteredIndices.add(i);
              }
            }

            final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
            final sheetHeight = MediaQuery.sizeOf(ctx).height *
                (bottomInset > 0 ? 0.85 : 0.72);

            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SizedBox(
                height: sheetHeight,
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
                      padding: const EdgeInsets.fromLTRB(22, 14, 14, 6),
                      child: Row(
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
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '출발 정거장 선택 (${uniqueStops.length}개)',
                              style: TextStyle(
                                fontSize: 17.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: '닫기',
                            onPressed: () => Navigator.pop(ctx),
                            icon: Icon(Icons.close, color: AppColors.subInk),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                      child: Text(
                        '탑승하실 출발 정거장을 선택하면 바로 도보 시간 입력으로 이어집니다.'
                            .keepAll,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.subInk,
                        ),
                      ),
                    ),
                    if (uniqueStops.length > 5) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TextField(
                          autofocus: false,
                          textInputAction: TextInputAction.search,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.ink,
                          ),
                          decoration: InputDecoration(
                            hintText: '정거장 이름 검색',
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
                    ],
                    const Divider(height: 1),
                    Expanded(
                      child: filteredIndices.isEmpty
                          ? Center(
                              child: Text(
                                '일치하는 정거장이 없어요.',
                                style: TextStyle(color: AppColors.muted),
                              ),
                            )
                          : ListView.separated(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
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
                                final stName = uniqueStops[realIdx];
                                final selected = stName == currentResolved;
                                final table = findTimetableFor(stName);

                                return InkWell(
                                  onTap: () {
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    Navigator.pop(ctx, (stopName: stName));
                                  },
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
                                          width: 32,
                                          child: Text(
                                            '${realIdx + 1}.',
                                            style: TextStyle(
                                              fontSize: 13.5,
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
                                                stName,
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: selected
                                                      ? FontWeight.w800
                                                      : FontWeight.w700,
                                                  color: selected
                                                      ? AppColors.primaryDark
                                                      : AppColors.ink,
                                                ),
                                              ),
                                              if (table != null &&
                                                  table.times.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  '첫차 ${table.times.first} ~ 막차 ${table.times.last} · 일 ${table.times.length}회',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: AppColors.muted,
                                                    fontFeatures: const [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          selected
                                              ? Icons.check_circle_rounded
                                              : Icons.chevron_right_rounded,
                                          color: selected
                                              ? AppColors.primary
                                              : AppColors.muted,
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
              ),
            );
          },
        );
      },
    );

    if (result != null && mounted) {
      setState(() {
        _selectedBoardingStopName = result.stopName;
        _customBusBoardingHm = null;
      });
      if (result.stopName != null) {
        _scrollToSection(_walkTimeSectionKey);
      }
    }
  }

  void _openFullBusBrowser() {
    _dismissKeyboard();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => AllBusesBrowserSheet(
        controller: widget.controller,
        terminal: _terminal,
        selectedStopId: _selectedOrigin?.matchedStop.id,
        flightDeparture: _draftFlight.departureDateTime,
        arrivalBufferMinutes: _bufferMinutes,
        onSelectOrigin: (picked) {
          _handleOriginRouteSelected(picked);
        },
        onSelectOriginWithStopTime: (picked, stopName, hmTime) {
          _dismissKeyboard();
          setState(() {
            _selectedOrigin = picked;
            _transportMode = TransportMode.bus;
            _selectedBoardingStopName = stopName;
            _customBusBoardingHm = hmTime;
          });
          _scrollToSection(_walkTimeSectionKey);
        },
      ),
    );
  }

  void _showComingSoonToast(String airportName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$airportName은 곧 지원될 예정이에요. 현재는 인천공항에 집중하고 있어요.'),
      ),
    );
  }

  void _searchSubwayStations([String? queryOverride]) {
    final q = queryOverride ?? _subwaySearchCtrl.text;
    setState(() {
      _subwayResults = SubwayRouteService.instance.searchStations(
        query: q,
        categoryFilter: _subwayCategoryFilter,
      );
    });
  }

  OriginLocation? _matchFallbackOriginForSubway(String stationRaw) {
    final pool = _allOrigins.isNotEmpty ? _allOrigins : _originResults;
    if (pool.isEmpty) return _selectedOrigin;
    final canon = SubwayRouteService.canonicalStationName(stationRaw);
    final hit = pool.where((o) {
      final s = o.matchedStop;
      return SubwayRouteService.canonicalStationName(s.subwayStation) ==
              canon ||
          s.stationName.contains(canon) ||
          s.keywords.any((k) => k.contains(canon));
    }).firstOrNull;
    return hit ?? _selectedOrigin ?? pool.first;
  }

  void _handleSubwayStationSelected(SubwayStationInfo picked) {
    _dismissKeyboard();
    final fallbackOrigin = _matchFallbackOriginForSubway(picked.stationName);
    setState(() {
      if (_selectedSubwayStationName != picked.displayName) {
        _customSubwayBoardingHm = null;
        if (!picked.hasArexExpress && picked.stationName != '서울역') {
          _useArexExpress = false;
        }
      }
      _selectedSubwayStationName = picked.displayName;
      _selectedOrigin ??= fallbackOrigin;
    });
    _scrollToSection(_walkTimeSectionKey);
  }

  void _showStep2RequiredToast() {
    final String msg;
    if (_transportMode == TransportMode.bus) {
      if (_selectedOrigin == null) {
        msg = '출발 노선과 출발 정거장을 선택해 주세요.';
      } else if (!_hasValidDepartureStopSelection) {
        msg = '출발 정거장을 선택해 주세요.';
      } else {
        msg = '정류장까지 도보 시간을 입력해 주세요.';
      }
    } else {
      if (!_hasValidDepartureStopSelection) {
        msg = '출발 지하철역을 선택해 주세요.';
      } else {
        msg = '지하철역까지 도보 시간을 입력해 주세요.';
      }
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showPastDepartureToast() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('현재 시각 이후의 항공편 출발 일시를 선택해 주세요.'),
        ),
      );
  }

  Future<void> _completeWizard() async {
    if (!_isStep2Complete || _customWalkMinutes == null) {
      return;
    }
    final baseOrigin =
        _selectedOrigin ??
        (_selectedSubwayStationName != null
            ? _matchFallbackOriginForSubway(_selectedSubwayStationName!)
            : null);
    if (baseOrigin == null) return;

    final stop = baseOrigin.matchedStop;
    final stops = _availableStopsFor(stop);
    final resolvedStopName = _transportMode == TransportMode.bus
        ? _resolveSelectedStopInList(stops, _selectedBoardingStopName)
        : null;
    final adjustedOrigin = OriginLocation(
      addressName: baseOrigin.addressName,
      lat: baseOrigin.lat,
      lng: baseOrigin.lng,
      matchedStop: stop,
      walkMinutes: _customWalkMinutes!,
    );

    final searchNeighborhood = _transportMode == TransportMode.bus
        ? _originSearchCtrl.text.trim()
        : (_selectedSubwayStationName ?? '');
    final isJustBusCode = RegExp(
      r'^[A-Za-z]?\d+(-\d+)?[A-Za-z]?$',
    ).hasMatch(searchNeighborhood);

    await widget.controller.createOrReplacePlan(
      flight: _draftFlight,
      origin: adjustedOrigin,
      arrivalBufferMinutes: _bufferMinutes,
      transportMode: _transportMode,
      countryTag: _countryTag,
      companionTag: _companionTag,
      homeAddress: (!isJustBusCode && searchNeighborhood.length >= 2)
          ? searchNeighborhood
          : '',
      busTimeConfirmed: true,
      customBusBoardingHm: _customBusBoardingHm,
      selectedBoardingStopName: resolvedStopName,
      selectedSubwayStationName: _selectedSubwayStationName,
      useArexExpress: _useArexExpress,
      customSubwayBoardingHm: _customSubwayBoardingHm,
    );

    if (widget.onCancelEdit != null) {
      widget.onCancelEdit!();
    }
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        leading: widget.onCancelEdit != null
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: widget.onCancelEdit,
              )
            : null,
        title: const Text('공항가는길'),
        actions: [
          IconButton(
            tooltip: AppColors.isDark ? '라이트 모드로 전환' : '다크 모드로 전환',
            icon: Icon(
              AppColors.isDark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 20,
              color: AppColors.subInk,
            ),
            onPressed: () => widget.controller.setThemeMode(
              AppColors.isDark ? ThemeMode.light : ThemeMode.dark,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text(
                '${_step + 1} / 3',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 상단 슬림 프로그레스 바
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 2, 22, 10),
              child: Row(
                children: List.generate(3, (idx) {
                  final active = idx <= _step;
                  return Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 4,
                      margin: EdgeInsets.only(right: idx < 2 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: active ? AppColors.primary : AppColors.lineLight,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
                child: _buildCurrentStepContent(),
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStepContent() {
    switch (_step) {
      case 0:
        return _buildStep1Flight();
      case 1:
        return _buildStep2OriginAndBuffer();
      default:
        return _buildStep3Tags();
    }
  }

  Widget _buildStep1Flight() {
    final dateFmt = DateFormat('M월 d일 (E)', 'ko_KR');
    final matchedAirline = AirlineCheckinService.resolve(_draftFlight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '언제 어느 공항에서\n출발하시나요?',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            height: 1.32,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '편명을 조회하거나 출발 시각을 직접 선택해 주세요.'.keepAll,
          style: TextStyle(
            fontSize: 14.5,
            color: AppColors.subInk,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 26),

        Text(
          '출발 터미널',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _terminalSelectCard(
                title: '인천공항 T1',
                subtitle: '제1여객터미널',
                selected: _terminal == AirportTerminal.t1,
                onTap: () => setState(() => _terminal = AirportTerminal.t1),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _terminalSelectCard(
                title: '인천공항 T2',
                subtitle: '제2여객터미널',
                selected: _terminal == AirportTerminal.t2,
                onTap: () => setState(() => _terminal = AirportTerminal.t2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _comingSoonRowCard(
                '김포공항',
                () => _showComingSoonToast('김포공항'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _comingSoonRowCard(
                '김해 · 제주공항',
                () => _showComingSoonToast('김해 · 제주공항'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        Text(
          '출발 일시',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _dateTimeCard(
                label: '출발 날짜',
                value: dateFmt.format(_selectedDate),
                icon: Icons.calendar_today_rounded,
                onTap: () async {
                  final now = DateTime.now();
                  final today = DateTime(now.year, now.month, now.day);
                  final initial = _selectedDate.isBefore(today)
                      ? today
                      : _selectedDate;
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: today,
                    lastDate: today.add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setState(() => _selectedDate = picked);
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _dateTimeCard(
                label: '이륙 시각',
                value:
                    '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                icon: Icons.access_time_rounded,
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _selectedTime,
                  );
                  if (picked != null) {
                    setState(() => _selectedTime = picked);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '항공편명 자동 조회 (선택)',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.subInk,
              ),
            ),
            if (matchedAirline != null)
              SoftBadge(text: '${matchedAirline.airlineName} 체크인 연동'),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _flightCodeCtrl,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
                decoration: InputDecoration(
                  hintText: '예: KE703, OZ102, 7C1101',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                  ),
                  filled: true,
                  fillColor: AppColors.surfaceSubtle,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _lookupFlightCode(),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _searchingFlight ? null : _lookupFlightCode,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  foregroundColor: AppColors.onInk,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _searchingFlight
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onInk,
                        ),
                      )
                    : const Text(
                        '조회',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),

        if (_flightSearchMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _apiFlightMatches.isNotEmpty ||
                      _flightSearchMessage!.contains('반영되었어요')
                  ? AppColors.greenSoft
                  : AppColors.amberSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _flightSearchMessage!.keepAll,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _apiFlightMatches.isNotEmpty ||
                        _flightSearchMessage!.contains('반영되었어요')
                    ? AppColors.green
                    : AppColors.amber,
                height: 1.45,
              ),
            ),
          ),
        ],

        if (_apiFlightMatches.length > 1) ...[
          const SizedBox(height: 12),
          ..._apiFlightMatches.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _applyMatchedFlight(f),
                child: Container(
                  padding: const EdgeInsets.all(14),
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
                              '${f.flightId} · ${f.destination}',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${f.airline} · 인천공항 ${f.terminal.code} · 카운터 ${f.checkinCounter}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.subInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        DateFormat('HH:mm').format(f.departureDateTime),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],

        const SizedBox(height: 16),
        TextField(
          controller: _destinationCtrl,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
          onChanged: (val) {
            if (!_userManuallyPickedCountry) {
              final inferred = _inferCountryTagFromDestination(val);
              if (inferred != null && inferred != _countryTag) {
                setState(() => _countryTag = inferred);
              }
            }
          },
          decoration: InputDecoration(
            hintText: '여행지 메모 (선택, 예: 도쿄, 오사카, 다낭)',
            hintStyle: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.muted,
            ),
            filled: true,
            fillColor: AppColors.surfaceSubtle,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 17,
                color: AppColors.subInk,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '항공기 출발 시각과 터미널은 항공사 사정에 따라 변경될 수 있으니 탑승 전 공식 안내를 꼭 확인해 주세요. 일정 생성 후에도 언제든 직접 수정할 수 있습니다.'
                      .keepAll,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.subInk,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStep2OriginAndBuffer() {
    final effectiveBaseOrigin =
        _selectedOrigin ??
        (_transportMode == TransportMode.subway &&
                _selectedSubwayStationName != null
            ? _matchFallbackOriginForSubway(_selectedSubwayStationName!)
            : null);

    final previewOrigin = effectiveBaseOrigin == null
        ? null
        : OriginLocation(
            addressName: effectiveBaseOrigin.addressName,
            lat: effectiveBaseOrigin.lat,
            lng: effectiveBaseOrigin.lng,
            matchedStop: effectiveBaseOrigin.matchedStop,
            walkMinutes: _customWalkMinutes ?? 0,
          );

    final uniqueStops =
        (_selectedOrigin != null && _transportMode == TransportMode.bus)
        ? _availableStopsFor(_selectedOrigin!.matchedStop)
        : const <String>[];
    final resolvedStopName = _resolveSelectedStopInList(
      uniqueStops,
      _selectedBoardingStopName,
    );

    final subwayEstimate =
        (_transportMode == TransportMode.subway &&
            _selectedSubwayStationName != null)
        ? SubwayRouteService.instance.estimateRoute(
            departureStation: _selectedSubwayStationName!,
            terminal: _terminal,
            useArexExpress: _useArexExpress,
            targetArrivalTime: _combinedDeparture.subtract(
              Duration(minutes: _bufferMinutes),
            ),
          )
        : null;

    ReverseSchedule? previewSchedule;
    if (previewOrigin != null && _isStep2Complete) {
      previewSchedule = ReverseTimelineEngine.calculate(
        TripPlan(
          flight: _draftFlight,
          origin: previewOrigin,
          arrivalBufferMinutes: _bufferMinutes,
          transportMode: _transportMode,
          checklist: const [],
          alertToggles: const {},
          customBusBoardingHm: _customBusBoardingHm,
          selectedBoardingStopName: resolvedStopName,
          selectedSubwayStationName: _selectedSubwayStationName,
          useArexExpress: _useArexExpress,
          customSubwayBoardingHm: _customSubwayBoardingHm,
        ),
      );
    }

    final hm = DateFormat('HH:mm');
    final isBus = _transportMode == TransportMode.bus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '어디서 출발하시나요?',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            height: 1.32,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          (isBus
                  ? '공항버스 노선과 탑승할 출발 정거장, 도보 시간을 선택해 주세요.'
                  : '출발할 지하철역과 역까지 도보 시간, 도착 여유시간을 선택해 주세요.')
              .keepAll,
          style: TextStyle(
            fontSize: 14.5,
            color: AppColors.subInk,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),

        // 이동 수단 최상단 배치: 버스 / 지하철·공항철도 즉시 전환
        Text(
          '이동 수단',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _modeSelectBox(
                label: '공항버스',
                selected: isBus,
                onTap: () {
                  _dismissKeyboard();
                  setState(() => _transportMode = TransportMode.bus);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _modeSelectBox(
                label: '지하철 · 공항철도',
                selected: !isBus,
                onTap: () {
                  _dismissKeyboard();
                  setState(() {
                    _transportMode = TransportMode.subway;
                    if (_subwayResults.isEmpty) {
                      _subwayResults = SubwayRouteService.instance
                          .searchStations(
                            query: _subwaySearchCtrl.text,
                            categoryFilter: _subwayCategoryFilter,
                          );
                    }
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        if (isBus) ...[
          // 권역 필터 필
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _regions.map((reg) {
                final selected = _regionFilter == reg;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _regionFilter = reg);
                      _searchOrigins();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.ink
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        reg,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: selected ? AppColors.onInk : AppColors.subInk,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _originSearchCtrl,
            textInputAction: TextInputAction.search,
            style: TextStyle(fontSize: 14.5, color: AppColors.ink),
            decoration: InputDecoration(
              hintText: '노선 번호(6009, A4100) 또는 동네·역 검색',
              hintStyle: TextStyle(fontSize: 14, color: AppColors.muted),
              prefixIcon: Icon(Icons.search, color: AppColors.muted),
              suffixIcon: _searchingOrigin
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (_originSearchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.cancel, size: 18),
                            onPressed: () {
                              _originSearchCtrl.clear();
                              _searchOrigins('');
                            },
                          )
                        : null),
              filled: true,
              fillColor: AppColors.surfaceSubtle,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: _searchOrigins,
            onSubmitted: (_) => _dismissKeyboard(),
          ),
          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '검색된 노선 ${_originResults.length}개',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              TextButton(
                onPressed: _openFullBusBrowser,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                child: Text(
                  '전체 $_totalAvailableBuses개 노선 크게 보기',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          Container(
            constraints: const BoxConstraints(maxHeight: 235),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(18),
            ),
            child: _originResults.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        '일치하는 노선이 없어요. 권역을 [전체]로 바꾸거나 다른 동네 이름으로 검색해 보세요.'
                            .keepAll,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: _originResults.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: AppColors.lineLight),
                    itemBuilder: (context, index) {
                      final item = _originResults[index];
                      final s = item.matchedStop;
                      final selected = _selectedOrigin?.matchedStop.id == s.id;
                      return InkWell(
                        onTap: () => _handleOriginRouteSelected(item),
                        child: Container(
                          color: selected
                              ? AppColors.primarySoft
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          s.busNo,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            color: selected
                                                ? AppColors.primaryDark
                                                : AppColors.ink,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${s.region} · ${PublicApiService.formatWon(s.fare)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      s.stationName.keepAll,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.subInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  _dismissKeyboard();
                                  BusTimetableSheet.show(
                                    context,
                                    stop: s,
                                    terminal: _terminal,
                                    flightDeparture:
                                        _draftFlight.departureDateTime,
                                    arrivalBufferMinutes: _bufferMinutes,
                                    initialStopName: selected
                                        ? resolvedStopName
                                        : null,
                                    activeBoardingHm: selected &&
                                            previewSchedule != null &&
                                            _transportMode == TransportMode.bus
                                        ? hm.format(
                                            previewSchedule.activeBoardingTime,
                                          )
                                        : null,
                                    onPickStopTime: (stopName, hmTime) {
                                      _dismissKeyboard();
                                      setState(() {
                                        _selectedOrigin = item;
                                        _transportMode = TransportMode.bus;
                                        _customBusBoardingHm = hmTime;
                                        _selectedBoardingStopName = stopName;
                                      });
                                      _scrollToSection(_walkTimeSectionKey);
                                    },
                                    onPickStopOnly: (stopName) {
                                      _dismissKeyboard();
                                      setState(() {
                                        _selectedOrigin = item;
                                        _transportMode = TransportMode.bus;
                                        _customBusBoardingHm = null;
                                        _selectedBoardingStopName = stopName;
                                      });
                                      _scrollToSection(_walkTimeSectionKey);
                                    },
                                  );
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  minimumSize: const Size(44, 30),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: const Text(
                                  '시간표',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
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
        ] else ...[
          // 지하철 · 공항철도 노선 필터 및 599개 수도권 전철역 검색
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: SubwayRouteService.categoryFilters.map((cat) {
                final selected = _subwayCategoryFilter == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _subwayCategoryFilter = cat);
                      _searchSubwayStations();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.ink
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: selected ? AppColors.onInk : AppColors.subInk,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _subwaySearchCtrl,
            textInputAction: TextInputAction.search,
            style: TextStyle(fontSize: 14.5, color: AppColors.ink),
            decoration: InputDecoration(
              hintText: '출발 지하철역 검색 (예: 강남, 잠실, 홍대입구, 판교)',
              hintStyle: TextStyle(fontSize: 14, color: AppColors.muted),
              prefixIcon: Icon(Icons.train_rounded, color: AppColors.muted),
              suffixIcon: _subwaySearchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.cancel, size: 18),
                      onPressed: () {
                        _subwaySearchCtrl.clear();
                        _searchSubwayStations('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: AppColors.surfaceSubtle,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: _searchSubwayStations,
            onSubmitted: (_) => _dismissKeyboard(),
          ),
          const SizedBox(height: 10),

          Text(
            '수도권 전철 · 공항철도 역 ${_subwayResults.length}개',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),

          Container(
            constraints: const BoxConstraints(maxHeight: 235),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(18),
            ),
            child: _subwayResults.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        '일치하는 지하철역이 없어요. 노선 필터를 [전체]로 바꾸거나 역 이름을 다시 확인해 주세요.'
                            .keepAll,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: _subwayResults.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: AppColors.lineLight),
                    itemBuilder: (context, index) {
                      final st = _subwayResults[index];
                      final selected =
                          _selectedSubwayStationName != null &&
                          SubwayRouteService.canonicalStationName(
                                _selectedSubwayStationName!,
                              ) ==
                              st.stationName;

                      return InkWell(
                        onTap: () => _handleSubwayStationSelected(st),
                        child: Container(
                          color: selected
                              ? AppColors.primarySoft
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      st.displayName,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? AppColors.primaryDark
                                            : AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      st.lineNames.join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.subInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  _dismissKeyboard();
                                  SubwayTimetableSheet.show(
                                    context,
                                    initialStationName: st.displayName,
                                    terminal: _terminal,
                                    initialUseArexExpress: _useArexExpress,
                                    flightDeparture:
                                        _draftFlight.departureDateTime,
                                    arrivalBufferMinutes: _bufferMinutes,
                                    activeBoardingHm: selected
                                        ? _customSubwayBoardingHm
                                        : null,
                                    onApplySelection:
                                        (stationName, useExpress, hmTime) {
                                          _dismissKeyboard();
                                          setState(() {
                                            _selectedSubwayStationName =
                                                stationName;
                                            _useArexExpress = useExpress;
                                            _customSubwayBoardingHm = hmTime;
                                            _selectedOrigin ??=
                                                _matchFallbackOriginForSubway(
                                                  stationName,
                                                );
                                          });
                                          _scrollToSection(_walkTimeSectionKey);
                                        },
                                  );
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  minimumSize: const Size(44, 30),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: const Text(
                                  '경로·시간표',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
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
        const SizedBox(height: 16),

        // 출발 정거장 / 출발 지하철역 선택 확인 섹션
        Container(
          key: _departureStopSectionKey,
          child: _buildDepartureStopSelector(
            previewOrigin: _selectedOrigin,
            uniqueStops: uniqueStops,
            resolvedStopName: resolvedStopName,
            subwayEstimate: subwayEstimate,
          ),
        ),
        const SizedBox(height: 20),

        // 정류장/역까지 도보 시간 (기본값 없음 · 사용자 필수 입력)
        Container(
          key: _walkTimeSectionKey,
          child: _buildWalkTimeInputSection(),
        ),
        const SizedBox(height: 20),

        Text(
          '공항 도착 여유시간',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _softOptionPill(
              label: '2시간 전',
              selected: _bufferMinutes == 120,
              onTap: () => setState(() => _bufferMinutes = 120),
            ),
            _softOptionPill(
              label: '2시간 30분 전',
              selected: _bufferMinutes == 150,
              onTap: () => setState(() => _bufferMinutes = 150),
            ),
            _softOptionPill(
              label: '3시간 전 권장',
              selected: _bufferMinutes == 180,
              onTap: () => setState(() => _bufferMinutes = 180),
            ),
            _softOptionPill(
              label: '3시간 30분 전',
              selected: _bufferMinutes == 210,
              onTap: () => setState(() => _bufferMinutes = 210),
            ),
          ],
        ),

        const SizedBox(height: 20),
        if (previewSchedule != null && previewOrigin != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '예상 출발 일정 (${hm.format(_combinedDeparture)} 이륙 기준)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    SoftBadge(
                      text: isBus
                          ? (previewSchedule.isOfficialTimetableApplied ||
                                    _customBusBoardingHm != null
                                ? '공식 시간표 반영'
                                : '역산 권장 기준')
                          : (previewSchedule.isSubwayTimetableApplied ||
                                    _customSubwayBoardingHm != null
                                ? 'DB 시간표 반영'
                                : '역간·환승 계산 반영'),
                      backgroundColor: AppColors.surfaceElevated,
                      textColor: AppColors.primaryDark,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${hm.format(previewSchedule.leaveHomeTime)} 집 출발 → ${hm.format(previewSchedule.activeBoardingTime)} 탑승 → ${hm.format(previewSchedule.activeAirportArrival)} 도착',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  (isBus
                          ? '운수사 공식 시간표(업데이트 ${previewOrigin.matchedStop.formattedUpdatedAt}) 기준이며, 실제 교통·배차 상황에 따라 달라질 수 있어요.'
                          : '${previewSchedule.effectiveSubwayRouteSummary} (${previewSchedule.effectiveSubwayBreakdownSummary}) 기준이며, 열차 배차에 따라 달라질 수 있어요.')
                      .keepAll,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.subInk,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(
                  isBus ? Icons.place_outlined : Icons.train_outlined,
                  size: 18,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    (isBus
                            ? (_selectedOrigin == null
                                  ? '출발 노선 · 출발 정거장 · 도보 시간을 입력하면 예상 집 출발 시각을 계산해 드려요.'
                                  : (!_hasValidDepartureStopSelection
                                        ? '출발 정거장을 선택하고 도보 시간을 입력하면 집 출발 · 탑승 시각이 표시됩니다.'
                                        : '정류장까지 도보 시간을 입력하면 예상 집 출발 · 탑승 시각이 표시됩니다.'))
                            : (!_hasValidDepartureStopSelection
                                  ? '출발 지하철역과 도보 시간을 입력하면 역간 주행·환승시간을 계산해 집 출발 시각을 알려드려요.'
                                  : '지하철역까지 도보 시간을 입력하면 예상 집 출발 · 탑승 시각이 표시됩니다.'))
                        .keepAll,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.subInk,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDepartureStopSelector({
    required OriginLocation? previewOrigin,
    required List<String> uniqueStops,
    required String? resolvedStopName,
    SubwayRouteEstimate? subwayEstimate,
  }) {
    final isBus = _transportMode == TransportMode.bus;
    final isSatisfied = _hasValidDepartureStopSelection;
    final selectedIdx = resolvedStopName != null
        ? uniqueStops.indexOf(resolvedStopName)
        : -1;
    final canToggleSeoulExpress =
        !isBus &&
        _selectedSubwayStationName != null &&
        (SubwayRouteService.canonicalStationName(_selectedSubwayStationName!) ==
                '서울역' ||
            (subwayEstimate?.legs.any((l) => l.fromStation == '서울역') ?? false));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isBus ? '출발 정거장 선택' : '출발 지하철역 · 역간 소요시간',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.subInk,
              ),
            ),
            SoftBadge(
              text: isSatisfied ? '선택 완료' : '필수 선택',
              backgroundColor: isSatisfied
                  ? AppColors.greenSoft
                  : AppColors.amberSoft,
              textColor: isSatisfied ? AppColors.green : AppColors.amber,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (isBus)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: previewOrigin == null
                ? null
                : () => _openDepartureStopPickerSheet(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSatisfied
                      ? Colors.transparent
                      : AppColors.primary.withValues(alpha: 0.45),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.place_rounded,
                    size: 18,
                    color: isSatisfied ? AppColors.primary : AppColors.muted,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      previewOrigin == null
                          ? '선택 안 함 (위에서 버스 노선을 먼저 선택해 주세요)'
                          : (resolvedStopName != null
                                ? '${selectedIdx >= 0 ? '${selectedIdx + 1}. ' : ''}$resolvedStopName'
                                : '선택 안 함 (출발 정거장을 선택해 주세요)'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: isSatisfied
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSatisfied ? AppColors.ink : AppColors.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: previewOrigin == null
                        ? AppColors.muted
                        : AppColors.ink,
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSatisfied
                    ? Colors.transparent
                    : AppColors.primary.withValues(alpha: 0.45),
                width: 1.2,
              ),
            ),
            child: !isSatisfied
                ? Row(
                    children: [
                      Icon(
                        Icons.train_outlined,
                        size: 18,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          '선택 안 함 (위에서 출발 지하철역을 먼저 선택해 주세요)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.train_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              '$_selectedSubwayStationName → 인천공항 ${_terminal.code}역',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          if (subwayEstimate != null)
                            SoftBadge(
                              text: '총 약 ${subwayEstimate.totalMinutes}분',
                              backgroundColor: AppColors.primarySoft,
                              textColor: AppColors.primaryDark,
                            ),
                        ],
                      ),
                      if (subwayEstimate != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          subwayEstimate.routeSummary.keepAll,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${subwayEstimate.breakdownSummary} · ${PublicApiService.formatWon(subwayEstimate.estimatedFare)}'
                              .keepAll,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.subInk,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (canToggleSeoulExpress) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _softOptionPill(
                                label: '일반열차',
                                selected: !_useArexExpress,
                                onTap: () => setState(() {
                                  _useArexExpress = false;
                                  _customSubwayBoardingHm = null;
                                }),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _softOptionPill(
                                label: '서울역 직통열차',
                                selected: _useArexExpress,
                                onTap: () => setState(() {
                                  _useArexExpress = true;
                                  _customSubwayBoardingHm = null;
                                }),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () {
                          _dismissKeyboard();
                          SubwayTimetableSheet.show(
                            context,
                            initialStationName: _selectedSubwayStationName!,
                            terminal: _terminal,
                            initialUseArexExpress: _useArexExpress,
                            flightDeparture: _draftFlight.departureDateTime,
                            arrivalBufferMinutes: _bufferMinutes,
                            activeBoardingHm: _customSubwayBoardingHm,
                            onApplySelection:
                                (stationName, useExpress, hmTime) {
                                  _dismissKeyboard();
                                  setState(() {
                                    _selectedSubwayStationName = stationName;
                                    _useArexExpress = useExpress;
                                    _customSubwayBoardingHm = hmTime;
                                    _selectedOrigin ??=
                                        _matchFallbackOriginForSubway(
                                          stationName,
                                        );
                                  });
                                },
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '환승 상세 · 열차 시간표 보기 ›',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        if (!isSatisfied) ...[
          const SizedBox(height: 6),
          Text(
            isBus
                ? (_selectedOrigin == null
                      ? '버스 노선을 탭하면 키보드가 닫히고 출발 정거장 선택 창이 바로 열립니다.'
                      : '탑승할 출발 정거장을 선택해야 다음 단계로 이동할 수 있어요.')
                : '탑승할 출발 지하철역을 선택해야 다음 단계로 이동할 수 있어요.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWalkTimeInputSection() {
    final isBus = _transportMode == TransportMode.bus;
    final isSatisfied = _hasValidWalkMinutes;
    const presetMinutes = [5, 10, 15, 20, 30];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isBus ? '정류장까지 도보 시간' : '지하철역까지 도보 시간',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.subInk,
              ),
            ),
            SoftBadge(
              text: isSatisfied ? '입력 완료' : '필수 입력',
              backgroundColor: isSatisfied
                  ? AppColors.greenSoft
                  : AppColors.amberSoft,
              textColor: isSatisfied ? AppColors.green : AppColors.amber,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSatisfied
                  ? Colors.transparent
                  : AppColors.primary.withValues(alpha: 0.45),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.directions_walk_rounded,
                size: 19,
                color: isSatisfied ? AppColors.primary : AppColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _walkMinutesCtrl,
                  focusNode: _walkMinutesFocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: InputDecoration(
                    hintText: '집에서 정거장까지 도보 시간 입력 (분)',
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onChanged: (val) {
                    final parsed = int.tryParse(val.trim());
                    setState(() {
                      _customWalkMinutes = (parsed != null && parsed >= 1)
                          ? parsed
                          : null;
                    });
                  },
                  onSubmitted: (_) => _dismissKeyboard(),
                  onTapOutside: (_) => _dismissKeyboard(),
                ),
              ),
              if (_walkMinutesCtrl.text.isNotEmpty)
                IconButton(
                  tooltip: '지우기',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.cancel, size: 17, color: AppColors.muted),
                  onPressed: () {
                    setState(() {
                      _walkMinutesCtrl.clear();
                      _customWalkMinutes = null;
                    });
                  },
                ),
              Text(
                '분',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: isSatisfied ? AppColors.ink : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: presetMinutes.map((min) {
            final selected = _customWalkMinutes == min;
            return GestureDetector(
              onTap: () {
                _dismissKeyboard();
                setState(() {
                  _customWalkMinutes = min;
                  _walkMinutesCtrl.text = '$min';
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primarySoft
                      : AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.lineLight,
                    width: selected ? 1.3 : 1,
                  ),
                ),
                child: Text(
                  '$min분',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? AppColors.primaryDark : AppColors.subInk,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (!isSatisfied) ...[
          const SizedBox(height: 6),
          Text(
            '정류장까지 도보 시간(분)을 직접 입력하거나 버튼을 눌러 선택해 주세요.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStep3Tags() {
    final previewChecklist = ChecklistTemplateService.generate(
      country: _countryTag,
      companion: _companionTag,
      flight: _draftFlight,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '어디로 누구와\n떠나시나요?',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            height: 1.32,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '여행지 입국신고서와 항공사 온라인 체크인, 필수 준비물을 맞춤 세팅해 드려요.'
              .keepAll,
          style: TextStyle(
            fontSize: 14.5,
            color: AppColors.subInk,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 26),

        Text(
          '여행 지역',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ChecklistTemplateService.countryOptions.map((c) {
            return _softOptionPill(
              label: c,
              selected: _countryTag == c,
              onTap: () => setState(() {
                _countryTag = c;
                _userManuallyPickedCountry = true;
              }),
            );
          }).toList(),
        ),
        const SizedBox(height: 26),

        Text(
          '동행 유형',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.subInk,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ChecklistTemplateService.companionOptions.map((cp) {
            return _softOptionPill(
              label: cp,
              selected: _companionTag == cp,
              onTap: () => setState(() => _companionTag = cp),
            );
          }).toList(),
        ),
        const SizedBox(height: 28),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '함께 챙겨드리는 맞춤 체크리스트 (${previewChecklist.length}개)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              ...previewChecklist
                  .where((e) => e.hasLink || e.isCustom)
                  .take(6)
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Icon(
                              Icons.circle,
                              size: 5,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.title.keepAll,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.subInk,
                                height: 1.4,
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

  Widget _buildBottomBar() {
    final isStep2Blocked = _step == 1 && !_isStep2Complete;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.lineLight)),
      ),
      child: Row(
        children: [
          if (_step > 0) ...[
            SizedBox(
              height: 54,
              child: OutlinedButton(
                onPressed: () => setState(() => _step--),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.subInk,
                  side: BorderSide(color: AppColors.line),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  '이전',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: isStep2Blocked ? _showStep2RequiredToast : null,
              child: SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: isStep2Blocked
                      ? null
                      : () async {
                          if (_step == 0) {
                            if (!_combinedDeparture.isAfter(DateTime.now())) {
                              _showPastDepartureToast();
                              return;
                            }
                            setState(() => _step++);
                          } else if (_step == 1) {
                            if (!_isStep2Complete) {
                              _showStep2RequiredToast();
                              return;
                            }
                            _dismissKeyboard();
                            setState(() => _step++);
                          } else {
                            if (!_combinedDeparture.isAfter(DateTime.now())) {
                              setState(() => _step = 0);
                              _showPastDepartureToast();
                              return;
                            }
                            if (!_isStep2Complete) {
                              setState(() => _step = 1);
                              _showStep2RequiredToast();
                              return;
                            }
                            await _completeWizard();
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.line,
                    disabledForegroundColor: AppColors.muted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    _step < 2 ? '다음' : '출국 일정 만들기',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _terminalSelectCard({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: selected ? AppColors.primaryDark : AppColors.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _comingSoonRowCard(String name, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            Text(
              '지원 예정',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateTimeCard({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: AppColors.muted),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _softOptionPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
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
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.primaryDark : AppColors.subInk,
          ),
        ),
      ),
    );
  }

  Widget _modeSelectBox({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.primaryDark : AppColors.subInk,
          ),
        ),
      ),
    );
  }
}
