import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/checklist_template_service.dart';
import '../services/public_api_service.dart';
import '../services/reverse_timeline_engine.dart';
import '../widgets/all_buses_browser_sheet.dart';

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

  String _countryTag = '일본';
  String _companionTag = '혼자';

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
      _countryTag = existing.countryTag;
      _companionTag = existing.companionTag;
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
    return FlightInfo(
      flightId: rawCode.isEmpty ? '직접입력' : rawCode,
      airline: _airline,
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

  void _applyMatchedFlight(FlightInfo info) {
    setState(() {
      _flightCodeCtrl.text = info.flightId;
      _destinationCtrl.text = info.destination;
      _terminal = info.terminal;
      _airline = info.airline;
      _checkinCounter = info.checkinCounter;
      _gate = info.gate;
      _selectedTime = TimeOfDay(
        hour: info.departureDateTime.hour,
        minute: info.departureDateTime.minute,
      );
      _flightSearchMessage =
          '✓ ${info.flightId} (${info.airline}) · ${info.destination} · 인천 ${info.terminal.code} ${DateFormat('HH:mm').format(info.departureDateTime)} 출발 정보가 적용되었습니다.';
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
      if (list.isNotEmpty && _selectedOrigin == null) {
        _selectedOrigin = list.first;
        _customWalkMinutes = list.first.walkMinutes;
      }
    });
  }

  void _openFullBusBrowser() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => AllBusesBrowserSheet(
        controller: widget.controller,
        terminal: _terminal,
        selectedStopId: _selectedOrigin?.matchedStop.id,
        onSelectOrigin: (picked) {
          setState(() {
            _selectedOrigin = picked;
            _customWalkMinutes = picked.walkMinutes;
          });
        },
      ),
    );
  }

  void _showComingSoonToast(String airportName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$airportName은 지원 예정입니다. 1차 출시 버전은 인천국제공항(T1·T2)을 우선 지원합니다.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _completeWizard() async {
    if (_selectedOrigin == null) return;
    final adjustedOrigin = OriginLocation(
      addressName: _selectedOrigin!.addressName,
      lat: _selectedOrigin!.lat,
      lng: _selectedOrigin!.lng,
      matchedStop: _selectedOrigin!.matchedStop,
      walkMinutes: _customWalkMinutes,
    );

    await widget.controller.createOrReplacePlan(
      flight: _draftFlight,
      origin: adjustedOrigin,
      arrivalBufferMinutes: _bufferMinutes,
      transportMode: _transportMode,
      countryTag: _countryTag,
      companionTag: _companionTag,
    );

    if (widget.onCancelEdit != null) {
      widget.onCancelEdit!();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        leading: widget.onCancelEdit != null
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: widget.onCancelEdit,
              )
            : null,
        title: Row(
          children: [
            const Text(
              '✈️ 공항가는길',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Text(
                '비로그인',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2563EB),
                ),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Row(
                children: List.generate(3, (idx) {
                  final active = idx <= _step;
                  return Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: idx < 2 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF2563EB)
                            : const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
    final dateFmt = DateFormat('yyyy년 M월 d일 (E)', 'ko_KR');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '어디서 언제 출발하시나요?',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          '출발 공항과 시간을 선택하거나 항공편명으로 스케줄을 조회해 보세요.',
          style: TextStyle(fontSize: 13.5, color: Color(0xFF6B7280)),
        ),
        const SizedBox(height: 20),

        const Text(
          '1. 출발 공항 · 터미널 선택',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.8,
          children: [
            _airportChip(
              label: '인천공항 T1',
              selected: _terminal == AirportTerminal.t1,
              onTap: () => setState(() => _terminal = AirportTerminal.t1),
            ),
            _airportChip(
              label: '인천공항 T2',
              selected: _terminal == AirportTerminal.t2,
              onTap: () => setState(() => _terminal = AirportTerminal.t2),
            ),
            _comingSoonAirportChip(
              label: '김포공항',
              onTap: () => _showComingSoonToast('김포공항'),
            ),
            _comingSoonAirportChip(
              label: '김해·제주공항',
              onTap: () => _showComingSoonToast('김해·제주공항'),
            ),
          ],
        ),
        const SizedBox(height: 20),

        const Text(
          '2. 출발 날짜 및 항공권 이륙 시각',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: OutlinedButton.icon(
                onPressed: () async {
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
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text(dateFmt.format(_selectedDate)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _selectedTime,
                  );
                  if (picked != null) {
                    setState(() => _selectedTime = picked);
                  }
                },
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(
                  '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        const Text(
          '3. 항공편명 자동 조회 (선택사항)',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _flightCodeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: '항공편명 입력 (예: KE703, OZ102)',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onSubmitted: (_) => _lookupFlightCode(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _searchingFlight ? null : _lookupFlightCode,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _searchingFlight
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('편명 조회'),
            ),
          ],
        ),

        if (_flightSearchMessage != null) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _flightSearchMessage!.startsWith('✓')
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _flightSearchMessage!.startsWith('✓')
                    ? const Color(0xFFA7F3D0)
                    : const Color(0xFFFDE68A),
              ),
            ),
            child: Text(
              _flightSearchMessage!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _flightSearchMessage!.startsWith('✓')
                    ? const Color(0xFF065F46)
                    : const Color(0xFF92400E),
                height: 1.4,
              ),
            ),
          ),
        ],

        if (_apiFlightMatches.length > 1) ...[
          const SizedBox(height: 10),
          const Text(
            '조회된 항공편을 선택해 주세요:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          ..._apiFlightMatches.map(
            (f) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFDBEAFE)),
              ),
              child: ListTile(
                dense: true,
                title: Text(
                  '${f.flightId} · ${f.destination} (${DateFormat('HH:mm').format(f.departureDateTime)} 출발)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${f.airline} · 인천 ${f.terminal.code} · 카운터 ${f.checkinCounter}',
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  size: 14,
                  color: Color(0xFF2563EB),
                ),
                onTap: () => _applyMatchedFlight(f),
              ),
            ),
          ),
        ],

        const SizedBox(height: 14),
        TextField(
          controller: _destinationCtrl,
          decoration: InputDecoration(
            labelText: '여행 목적지 메모 (선택, 예: 도쿄, 오사카, 다낭)',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
        ),
      );
    }

    final hm = DateFormat('HH:mm');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                '출발 위치 & 공항버스 선택',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
            ),
            TextButton.icon(
              onPressed: _openFullBusBrowser,
              icon: const Icon(Icons.fullscreen, size: 18),
              label: Text('전체 $_totalAvailableBuses개 보기'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          '서울 전 노선·심야·경기·인천·지방 전체 공항버스를 번호나 동네명으로 검색하세요.',
          style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
        ),
        const SizedBox(height: 12),

        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _regions.map((reg) {
              final selected = _regionFilter == reg;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(reg),
                  selected: selected,
                  selectedColor: const Color(0xFF2563EB),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : const Color(0xFF374151),
                  ),
                  onSelected: (_) {
                    setState(() => _regionFilter = reg);
                    _searchOrigins();
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),

        TextField(
          controller: _originSearchCtrl,
          decoration: InputDecoration(
            hintText: '버스번호(6009, 6020, N6000, A4100) 또는 동네·역 검색',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchingOrigin
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : (_originSearchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _originSearchCtrl.clear();
                            _searchOrigins('');
                          },
                        )
                      : null),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onChanged: _searchOrigins,
        ),
        const SizedBox(height: 8),

        Text(
          '조회된 노선 ${_originResults.length}개 (탭하여 선택)',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF6B7280),
          ),
        ),
        const SizedBox(height: 6),

        Container(
          constraints: const BoxConstraints(maxHeight: 250),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: _originResults.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(
                    child: Text(
                      '검색 조건에 맞는 노선이 없습니다. 권역을 [전체]로 바꾸거나 다른 동네명을 입력해 보세요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: _originResults.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFF3F4F6)),
                  itemBuilder: (context, index) {
                    final item = _originResults[index];
                    final s = item.matchedStop;
                    final selected =
                        _selectedOrigin?.matchedStop.id == s.id &&
                        _selectedOrigin?.addressName == item.addressName;
                    return ListTile(
                      dense: true,
                      selected: selected,
                      selectedTileColor: const Color(0xFFEFF6FF),
                      title: Text(
                        '[${s.busNo}] ${s.stationName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        '${s.region} · ${s.busType} · 첫차 ${s.firstBus}~막차 ${s.lastBus} (배차 ${s.intervalMin}분) · ${PublicApiService.formatWon(s.fare)}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: selected
                          ? const Icon(
                              Icons.check_circle,
                              color: Color(0xFF2563EB),
                            )
                          : null,
                      onTap: () {
                        setState(() {
                          _selectedOrigin = item;
                          _customWalkMinutes = item.walkMinutes;
                        });
                      },
                    );
                  },
                ),
        ),
        const SizedBox(height: 14),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '정류장·역까지 캐리어 도보 시간',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            Row(
              children: [
                IconButton.outlined(
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    if (_customWalkMinutes > 2) {
                      setState(() => _customWalkMinutes--);
                    }
                  },
                  icon: const Icon(Icons.remove, size: 16),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '$_customWalkMinutes분',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                IconButton.outlined(
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    if (_customWalkMinutes < 45) {
                      setState(() => _customWalkMinutes++);
                    }
                  },
                  icon: const Icon(Icons.add, size: 16),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        const Text(
          '공항 도착 희망 여유시간',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _bufferChip(120, '2시간 전'),
            _bufferChip(150, '2.5시간 전'),
            _bufferChip(180, '3시간 전 (추천)'),
            _bufferChip(210, '3.5시간 전 (성수기)'),
          ],
        ),
        const SizedBox(height: 14),

        SegmentedButton<TransportMode>(
          segments: const [
            ButtonSegment(
              value: TransportMode.bus,
              icon: Icon(Icons.directions_bus),
              label: Text('공항버스 중심'),
            ),
            ButtonSegment(
              value: TransportMode.subway,
              icon: Icon(Icons.subway),
              label: Text('지하철·철도'),
            ),
          ],
          selected: {_transportMode},
          onSelectionChanged: (s) => setState(() => _transportMode = s.first),
        ),
        const SizedBox(height: 14),

        if (previewSchedule != null && previewOrigin != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '⚡ 실시간 역산 미리보기 (${hm.format(_combinedDeparture)} ${_terminal.code} 이륙 기준)',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '🏠 집 출발: ${hm.format(previewSchedule.leaveHomeTime)} (도보 $_customWalkMinutes분 + 대기 5분)',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _transportMode == TransportMode.bus
                      ? '🚌 ${previewOrigin.matchedStop.busNo}번 탑승: ${hm.format(previewSchedule.activeBoardingTime)} → 공항 ${hm.format(previewSchedule.activeAirportArrival)} 도착'
                      : '🚇 ${previewOrigin.matchedStop.subwayStation} 탑승: ${hm.format(previewSchedule.activeBoardingTime)} → 공항 ${hm.format(previewSchedule.activeAirportArrival)} 도착',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF4B5563),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStep3Tags() {
    final previewChecklist = ChecklistTemplateService.generate(
      country: _countryTag,
      companion: _companionTag,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '누구와 어디로 떠나시나요?',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          '전자입국신고서·입국규정 공식 링크와 eSIM·준비물 체크리스트를 한 번에 세팅해 드려요.',
          style: TextStyle(fontSize: 13.5, color: Color(0xFF6B7280)),
        ),
        const SizedBox(height: 22),

        const Text(
          '여행 국가 / 권역',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ChecklistTemplateService.countryOptions.map((c) {
            final selected = _countryTag == c;
            return ChoiceChip(
              label: Text(c),
              selected: selected,
              selectedColor: const Color(0xFFDBEAFE),
              labelStyle: TextStyle(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFF374151),
              ),
              onSelected: (_) => setState(() => _countryTag = c),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        const Text(
          '동행 유형',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ChecklistTemplateService.companionOptions.map((cp) {
            final selected = _companionTag == cp;
            return ChoiceChip(
              label: Text(cp),
              selected: selected,
              selectedColor: const Color(0xFFDBEAFE),
              labelStyle: TextStyle(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFF374151),
              ),
              onSelected: (_) => setState(() => _companionTag = cp),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFA7F3D0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '✨ 자동 생성될 맞춤 체크리스트 & 바로가기 링크 (${previewChecklist.length}개)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF065F46),
                ),
              ),
              const SizedBox(height: 8),
              ...previewChecklist
                  .where((e) => e.hasLink || e.isCustom)
                  .take(6)
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• [${item.tag}] ${item.title}${item.hasLink ? ' 🔗' : ''}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF047857),
                        ),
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
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          if (_step > 0) ...[
            OutlinedButton(
              onPressed: () => setState(() => _step--),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 15,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: const Text('이전'),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: FilledButton(
              onPressed: () {
                if (_step < 2) {
                  setState(() => _step++);
                } else {
                  _completeWizard();
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: Text(
                _step < 2 ? '다음 단계로 →' : '출국 타임라인 & 알림 생성하기 🚀',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _airportChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF2563EB) : const Color(0xFFE5E7EB),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: selected
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFF111827),
              ),
            ),
            Icon(
              Icons.flight_takeoff,
              size: 16,
              color: selected
                  ? const Color(0xFF2563EB)
                  : const Color(0xFF9CA3AF),
            ),
          ],
        ),
      ),
    );
  }

  Widget _comingSoonAirportChip({
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                color: Color(0xFF9CA3AF),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '지원예정',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6B7280),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bufferChip(int mins, String label) {
    final selected = _bufferMinutes == mins;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFFDBEAFE),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        color: selected ? const Color(0xFF1D4ED8) : const Color(0xFF374151),
      ),
      onSelected: (_) => setState(() => _bufferMinutes = mins),
    );
  }
}
