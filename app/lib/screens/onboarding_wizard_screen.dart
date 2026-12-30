import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/airline_checkin_service.dart';
import '../services/checklist_template_service.dart';
import '../services/public_api_service.dart';
import '../services/reverse_timeline_engine.dart';
import '../theme/app_theme.dart';
import '../widgets/all_buses_browser_sheet.dart';
import '../widgets/bus_timetable_sheet.dart';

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
  final TextEditingController _originSearchCtrl = TextEditingController();
  List<OriginLocation> _originResults = [];
  OriginLocation? _selectedOrigin;
  int _totalAvailableBuses = 0;
  int _customWalkMinutes = 7;
  int _bufferMinutes = 180;
  TransportMode _transportMode = TransportMode.bus;
  bool _searchingOrigin = false;
  String? _customBusBoardingHm;
  String? _selectedBoardingStopName;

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
      _bufferMinutes = existing.arrivalBufferMinutes;
      _transportMode = existing.transportMode;
      _customBusBoardingHm = existing.customBusBoardingHm;
      _selectedBoardingStopName = existing.selectedBoardingStopName;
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
    final all = await widget.controller.apiService.getAllAirportBuses();
    final origins = await widget.controller.apiService.searchOrigins(
      query: '',
      regionFilter: _regionFilter,
    );
    if (!mounted) return;
    setState(() {
      _totalAvailableBuses = all.length;
      _originResults = origins;
      _selectedOrigin ??= origins.isNotEmpty ? origins.first : null;
      _customWalkMinutes = _selectedOrigin?.walkMinutes ?? 7;
    });
  }

  @override
  void dispose() {
    _flightCodeCtrl.dispose();
    _destinationCtrl.dispose();
    _originSearchCtrl.dispose();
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

  /// 검색창에 동네·역 이름(예: 강남역, 합정, 수원역)을 입력한 상태라면 해당 노선 내 일치 정거장을 자동 매칭
  String? _matchStopFromSearchQuery(TransportStop stop, String rawQuery) {
    final q = rawQuery.trim();
    if (q.length < 2) return null;
    // 노선 번호만 검색한 경우(예: '6009', 'A4100')는 기점 유지
    if (RegExp(r'^[A-Za-z]?\d+(-\d+)?[A-Za-z]?$').hasMatch(q)) return null;

    final candidates = stop.cityStopTimetables.isNotEmpty
        ? stop.cityStopTimetables
            .map((t) => t.stopName)
            .where((s) => s.isNotEmpty && !s.contains('인천공항'))
            .toList()
        : stop.apiRouteStops
            .where((s) => s.isNotEmpty && !s.contains('인천공항'))
            .toList();
    if (candidates.isEmpty) return null;

    final tokens = q
        .split(RegExp(r'[\s,·/-]+'))
        .map((t) => t.trim())
        .where((t) => t.length >= 2)
        .toList();

    for (final tok in [q, ...tokens]) {
      final exactOrSub = candidates
          .where((s) => s.toLowerCase().contains(tok.toLowerCase()))
          .firstOrNull;
      if (exactOrSub != null) return exactOrSub;

      final fuzzy = candidates
          .where((s) => TransportStop.isSameOrFuzzyStop(s, tok))
          .firstOrNull;
      if (fuzzy != null) return fuzzy;
    }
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
      if (list.isNotEmpty) {
        if (_selectedOrigin == null || q.trim().length >= 2) {
          final first = list.first;
          final matchedStopName = _matchStopFromSearchQuery(
            first.matchedStop,
            q,
          );
          if (_selectedOrigin == null || matchedStopName != null) {
            _selectedOrigin = first;
            _customWalkMinutes = first.walkMinutes;
            if (matchedStopName != null) {
              _selectedBoardingStopName = matchedStopName;
              _customBusBoardingHm = null;
            }
          }
        }
      }
    });
  }

  void _openFullBusBrowser() {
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
          setState(() {
            _selectedOrigin = picked;
            _customWalkMinutes = picked.walkMinutes;
            _customBusBoardingHm = null;
            _selectedBoardingStopName = null;
          });
        },
        onSelectOriginWithStopTime: (picked, stopName, hmTime) {
          setState(() {
            _selectedOrigin = picked;
            _customWalkMinutes = picked.walkMinutes;
            _transportMode = TransportMode.bus;
            _selectedBoardingStopName = stopName;
            _customBusBoardingHm = hmTime;
          });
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

  Future<void> _completeWizard() async {
    if (_selectedOrigin == null) return;
    final stop = _selectedOrigin!.matchedStop;
    final matchedFromQuery = _matchStopFromSearchQuery(
      stop,
      _originSearchCtrl.text,
    );
    final defaultStopName =
        matchedFromQuery ??
        (stop.cityStopTimetables.isNotEmpty
            ? stop.cityStopTimetables.first.stopName
            : stop.apiRouteStops
                .where((s) => s.isNotEmpty && !s.contains('인천공항'))
                .firstOrNull);
    final adjustedOrigin = OriginLocation(
      addressName: _selectedOrigin!.addressName,
      lat: _selectedOrigin!.lat,
      lng: _selectedOrigin!.lng,
      matchedStop: stop,
      walkMinutes: _customWalkMinutes,
    );

    final searchNeighborhood = _originSearchCtrl.text.trim();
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
      selectedBoardingStopName: _selectedBoardingStopName ?? defaultStopName,
    );

    if (widget.onCancelEdit != null) {
      widget.onCancelEdit!();
    }
  }

  @override
  Widget build(BuildContext context) {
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
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text(
                '${_step + 1} / 3',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                  fontFeatures: [FontFeature.tabularFigures()],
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
          style: const TextStyle(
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
          style: const TextStyle(
            fontSize: 14.5,
            color: AppColors.subInk,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 26),

        const Text(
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

        const Text(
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
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime.now().subtract(const Duration(days: 1)),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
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
            const Text(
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
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
                decoration: InputDecoration(
                  hintText: '예: KE703, OZ102, 7C1101',
                  hintStyle: const TextStyle(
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
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _searchingFlight
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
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
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${f.airline} · 인천공항 ${f.terminal.code} · 카운터 ${f.checkinCounter}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.subInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        DateFormat('HH:mm').format(f.departureDateTime),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                          fontFeatures: [FontFeature.tabularFigures()],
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
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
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
            hintStyle: const TextStyle(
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
              const Icon(
                Icons.info_outline_rounded,
                size: 17,
                color: AppColors.subInk,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '항공기 출발 시각과 터미널은 항공사 사정에 따라 변경될 수 있으니 탑승 전 공식 안내를 꼭 확인해 주세요. 일정 생성 후에도 언제든 직접 수정할 수 있습니다.'
                      .keepAll,
                  style: const TextStyle(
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
    final previewOrigin = _selectedOrigin == null
        ? null
        : OriginLocation(
            addressName: _selectedOrigin!.addressName,
            lat: _selectedOrigin!.lat,
            lng: _selectedOrigin!.lng,
            matchedStop: _selectedOrigin!.matchedStop,
            walkMinutes: _customWalkMinutes,
          );

    ReverseSchedule? previewSchedule;
    if (previewOrigin != null) {
      previewSchedule = ReverseTimelineEngine.calculate(
        TripPlan(
          flight: _draftFlight,
          origin: previewOrigin,
          arrivalBufferMinutes: _bufferMinutes,
          transportMode: _transportMode,
          checklist: const [],
          alertToggles: const {},
          customBusBoardingHm: _customBusBoardingHm,
          selectedBoardingStopName: _selectedBoardingStopName,
        ),
      );
    }

    final hm = DateFormat('HH:mm');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 타이틀 단독 배치로 잘림 및 어색한 줄바꿈 원천 차단
        const Text(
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
          '공항버스 노선과 탑승할 출발 정거장, 도착 여유시간을 선택해 주세요.'
              .keepAll,
          style: const TextStyle(
            fontSize: 14.5,
            color: AppColors.subInk,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 18),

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
                      color: selected ? AppColors.ink : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      reg,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppColors.subInk,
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
          decoration: InputDecoration(
            hintText: '노선 번호(6009, A4100) 또는 동네·역 검색',
            hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
            prefixIcon: const Icon(Icons.search, color: AppColors.muted),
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
        ),
        const SizedBox(height: 10),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '검색된 노선 ${_originResults.length}개',
              style: const TextStyle(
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
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                        height: 1.45,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: _originResults.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColors.lineLight),
                  itemBuilder: (context, index) {
                    final item = _originResults[index];
                    final s = item.matchedStop;
                    final selected = _selectedOrigin?.matchedStop.id == s.id;
                    return InkWell(
                      onTap: () {
                        final matchedStop = _matchStopFromSearchQuery(
                          s,
                          _originSearchCtrl.text,
                        );
                        setState(() {
                          if (_selectedOrigin?.matchedStop.id != s.id) {
                            _customBusBoardingHm = null;
                            _selectedBoardingStopName = matchedStop;
                          } else if (matchedStop != null) {
                            _selectedBoardingStopName = matchedStop;
                            _customBusBoardingHm = null;
                          }
                          _selectedOrigin = item;
                          _customWalkMinutes = item.walkMinutes;
                        });
                      },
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
                                        style: const TextStyle(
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
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.subInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () => BusTimetableSheet.show(
                                context,
                                stop: s,
                                terminal: _terminal,
                                flightDeparture: _draftFlight.departureDateTime,
                                arrivalBufferMinutes: _bufferMinutes,
                                initialStopName: selected
                                    ? (_selectedBoardingStopName ??
                                          previewSchedule
                                              ?.matchedOfficialStopName)
                                    : null,
                                activeBoardingHm: selected &&
                                        previewSchedule != null &&
                                        _transportMode == TransportMode.bus
                                    ? hm.format(
                                        previewSchedule.activeBoardingTime,
                                      )
                                    : null,
                                onPickStopTime: (stopName, hmTime) {
                                  setState(() {
                                    _selectedOrigin = item;
                                    _customWalkMinutes = item.walkMinutes;
                                    _transportMode = TransportMode.bus;
                                    _customBusBoardingHm = hmTime;
                                    _selectedBoardingStopName = stopName;
                                  });
                                },
                                onPickStopOnly: (stopName) {
                                  setState(() {
                                    _selectedOrigin = item;
                                    _customWalkMinutes = item.walkMinutes;
                                    _transportMode = TransportMode.bus;
                                    _customBusBoardingHm = null;
                                    _selectedBoardingStopName = stopName;
                                  });
                                },
                              ),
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
                              const Icon(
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
        const SizedBox(height: 20),

        // 도보 시간 조정
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '정류장까지 도보 시간',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              Row(
                children: [
                  _circleIconBtn(Icons.remove, () {
                    if (_customWalkMinutes > 2) {
                      setState(() => _customWalkMinutes--);
                    }
                  }),
                  SizedBox(
                    width: 52,
                    child: Text(
                      '$_customWalkMinutes분',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  _circleIconBtn(Icons.add, () {
                    if (_customWalkMinutes < 45) {
                      setState(() => _customWalkMinutes++);
                    }
                  }),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        const Text(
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

        const Text(
          '이동 수단',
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
              child: _modeSelectBox(
                label: '공항버스',
                selected: _transportMode == TransportMode.bus,
                onTap: () => setState(() => _transportMode = TransportMode.bus),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _modeSelectBox(
                label: '지하철 · 공항철도',
                selected: _transportMode == TransportMode.subway,
                onTap: () =>
                    setState(() => _transportMode = TransportMode.subway),
              ),
            ),
          ],
        ),

        if (previewSchedule != null && previewOrigin != null) ...[
          if (_transportMode == TransportMode.bus) ...[
            Builder(
              builder: (_) {
                final routeStopNames =
                    previewOrigin.matchedStop.cityStopTimetables.isNotEmpty
                        ? previewOrigin.matchedStop.cityStopTimetables
                            .map((t) => t.stopName)
                            .where((s) => !s.contains('인천공항'))
                            .toList()
                        : previewOrigin.matchedStop.apiRouteStops
                            .where((s) => s.isNotEmpty && !s.contains('인천공항'))
                            .toList();
                if (routeStopNames.isEmpty) return const SizedBox.shrink();

                final uniqueStops = <String>[];
                final seen = <String>{};
                for (final s in routeStopNames) {
                  if (seen.add(s)) uniqueStops.add(s);
                }

                final currentStop = uniqueStops.contains(
                  _selectedBoardingStopName ??
                      previewSchedule!.matchedOfficialStopName,
                )
                    ? (_selectedBoardingStopName ??
                        previewSchedule!.matchedOfficialStopName!)
                    : uniqueStops.first;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    const Text(
                      '출발 정거장 선택',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.subInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: currentStop,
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
                          items: List.generate(uniqueStops.length, (i) {
                            final stName = uniqueStops[i];
                            return DropdownMenuItem<String>(
                              value: stName,
                              child: Text(
                                '${i + 1}. $stName',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                          onChanged: (pickedStop) {
                            setState(() {
                              _selectedBoardingStopName = pickedStop;
                              _customBusBoardingHm = null;
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 20),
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
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    if (_transportMode == TransportMode.bus)
                      SoftBadge(
                        text: previewSchedule.isOfficialTimetableApplied ||
                                _customBusBoardingHm != null
                            ? '공식 시간표 반영'
                            : '역산 권장 기준',
                        backgroundColor: Colors.white,
                        textColor: AppColors.primaryDark,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${hm.format(previewSchedule.leaveHomeTime)} 집 출발 → ${hm.format(previewSchedule.activeBoardingTime)} 탑승 → ${hm.format(previewSchedule.activeAirportArrival)} 도착',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                if (_transportMode == TransportMode.bus) ...[
                  const SizedBox(height: 6),
                  Text(
                    '운수사 공식 시간표(업데이트 ${previewOrigin.matchedStop.formattedUpdatedAt}) 기준이며, 실제 교통·배차 상황에 따라 달라질 수 있어요.'
                        .keepAll,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.subInk,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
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
        const Text(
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
          style: const TextStyle(
            fontSize: 14.5,
            color: AppColors.subInk,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 26),

        const Text(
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

        const Text(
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
                style: const TextStyle(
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
                          const Padding(
                            padding: EdgeInsets.only(top: 5),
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
                              style: const TextStyle(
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
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
      decoration: const BoxDecoration(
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
                  side: const BorderSide(color: AppColors.line),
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
            child: SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: () async {
                  if (_step < 2) {
                    setState(() => _step++);
                  } else {
                    await _completeWizard();
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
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
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            const Text(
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
              value,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: [FontFeature.tabularFigures()],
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

  Widget _circleIconBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 17, color: AppColors.ink),
      ),
    );
  }
}
