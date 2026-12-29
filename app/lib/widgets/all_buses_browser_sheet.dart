import 'package:flutter/material.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';

class AllBusesBrowserSheet extends StatefulWidget {
  final TripController controller;
  final AirportTerminal terminal;
  final String? selectedStopId;
  final ValueChanged<OriginLocation> onSelectOrigin;

  const AllBusesBrowserSheet({
    super.key,
    required this.controller,
    required this.terminal,
    this.selectedStopId,
    required this.onSelectOrigin,
  });

  @override
  State<AllBusesBrowserSheet> createState() => _AllBusesBrowserSheetState();
}

class _AllBusesBrowserSheetState extends State<AllBusesBrowserSheet> {
  static const List<String> _regions = ['전체', '서울', '경기', '인천', '심야', '지방'];
  String _selectedRegion = '전체';
  final TextEditingController _searchCtrl = TextEditingController();
  List<OriginLocation> _results = [];
  int _totalBusCount = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBuses();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBuses() async {
    setState(() => _loading = true);
    final all = await widget.controller.apiService.getAllAirportBuses();
    final filtered = await widget.controller.apiService.searchOrigins(
      query: _searchCtrl.text,
      regionFilter: _selectedRegion,
    );
    if (!mounted) return;
    setState(() {
      _totalBusCount = all.length;
      _results = filtered;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return SizedBox(
      height: media.size.height * 0.86,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1D5DB),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '🚍 인천공항 공항버스 전체 조회 ($_totalBusCount개 노선)',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: '버스번호(6009, N6000, A4100, 3300) 또는 동네·역 검색',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _loadBuses();
                        },
                      )
                    : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (_) => _loadBuses(),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _regions.map((reg) {
                  final selected = _selectedRegion == reg;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(reg),
                      selected: selected,
                      selectedColor: const Color(0xFF2563EB),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white
                            : const Color(0xFF374151),
                      ),
                      onSelected: (_) {
                        setState(() => _selectedRegion = reg);
                        _loadBuses();
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '검색 결과 ${_results.length}개 노선 (${widget.terminal.code} 소요시간 기준)',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                  ? const Center(
                      child: Text(
                        '일치하는 노선이 없습니다. 다른 동네명이나 버스번호로 검색해 보세요.',
                        style: TextStyle(color: Color(0xFF9CA3AF)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final item = _results[idx];
                        final stop = item.matchedStop;
                        final selected = widget.selectedStopId == stop.id;
                        final rideMin = stop.busRideMinutesFor(widget.terminal);

                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            widget.onSelectOrigin(item);
                            Navigator.pop(context);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFEFF6FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF2563EB)
                                    : const Color(0xFFE5E7EB),
                                width: selected ? 1.6 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: stop.region == '심야'
                                                ? const Color(0xFF1E293B)
                                                : const Color(0xFF2563EB),
                                            borderRadius: BorderRadius.circular(
                                              7,
                                            ),
                                          ),
                                          child: Text(
                                            stop.busNo,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          '${stop.region} · ${stop.busType}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF4B5563),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      PublicApiService.formatWon(stop.fare),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        color: Color(0xFF1D4ED8),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  stop.stationName,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '첫차 ${stop.firstBus} ~ 막차 ${stop.lastBus} · 배차 약 ${stop.intervalMin}분 · ${widget.terminal.code} 약 $rideMin분 소요',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF6B7280),
                                  ),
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
  }
}
