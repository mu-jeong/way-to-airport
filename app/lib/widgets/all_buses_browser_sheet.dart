import 'package:flutter/material.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../services/public_api_service.dart';
import '../theme/app_theme.dart';
import 'bus_timetable_sheet.dart';

class AllBusesBrowserSheet extends StatefulWidget {
  final TripController controller;
  final AirportTerminal terminal;
  final String? selectedStopId;
  final DateTime? flightDeparture;
  final int? arrivalBufferMinutes;
  final ValueChanged<OriginLocation> onSelectOrigin;
  final void Function(OriginLocation origin, String stopName, String? hmTime)?
  onSelectOriginWithStopTime;

  const AllBusesBrowserSheet({
    super.key,
    required this.controller,
    required this.terminal,
    this.selectedStopId,
    this.flightDeparture,
    this.arrivalBufferMinutes,
    required this.onSelectOrigin,
    this.onSelectOriginWithStopTime,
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
    AppColors.sync(context);
    final media = MediaQuery.of(context);
    return SizedBox(
      height: media.size.height * 0.86,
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
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '공항버스 노선 찾기',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '전국 $_totalBusCount개 인천공항 운행 노선',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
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

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _searchCtrl,
              style: TextStyle(fontSize: 14, color: AppColors.ink),
              decoration: InputDecoration(
                hintText: '노선 번호(6009, A4100) 또는 동네·역 이름',
                hintStyle: TextStyle(
                  fontSize: 14,
                  color: AppColors.muted,
                ),
                prefixIcon: Icon(Icons.search, color: AppColors.muted),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.cancel, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _loadBuses();
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.surfaceSubtle,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) => _loadBuses(),
            ),
          ),
          const SizedBox(height: 12),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: _regions.map((reg) {
                final selected = _selectedRegion == reg;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _selectedRegion = reg);
                      _loadBuses();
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
          const Divider(),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        '일치하는 노선이 없어요.\n권역을 [전체]로 바꾸거나 다른 역·동네 이름으로 검색해 보세요.'
                            .keepAll,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.muted,
                          height: 1.5,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final item = _results[idx];
                      final stop = item.matchedStop;
                      final selected = widget.selectedStopId == stop.id;
                      final rideMin = stop.busRideMinutesFor(widget.terminal);

                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          Navigator.pop(context);
                          widget.onSelectOrigin(item);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primarySoft
                                : AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(18),
                            border: selected
                                ? Border.all(
                                    color: AppColors.primary,
                                    width: 1.5,
                                  )
                                : null,
                          ),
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
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${stop.region} · ${stop.busType}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.subInk,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => BusTimetableSheet.show(
                                      context,
                                      stop: stop,
                                      terminal: widget.terminal,
                                      flightDeparture: widget.flightDeparture,
                                      arrivalBufferMinutes:
                                          widget.arrivalBufferMinutes,
                                      onPickStopTime:
                                          widget.onSelectOriginWithStopTime !=
                                              null
                                          ? (stopName, hmTime) {
                                              widget.onSelectOriginWithStopTime!(
                                                item,
                                                stopName,
                                                hmTime,
                                              );
                                              Navigator.pop(context);
                                            }
                                          : null,
                                      onPickStopOnly:
                                          widget.onSelectOriginWithStopTime !=
                                              null
                                          ? (stopName) {
                                              widget.onSelectOriginWithStopTime!(
                                                item,
                                                stopName,
                                                null,
                                              );
                                              Navigator.pop(context);
                                            }
                                          : null,
                                    ),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: const Text(
                                      '시간표',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                stop.stationName.keepAll,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '첫차 ${stop.firstBus} ~ 막차 ${stop.lastBus} · 약 ${stop.intervalMin}분 간격 · ${widget.terminal.code} 약 $rideMin분 · ${PublicApiService.formatWon(stop.fare)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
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
    );
  }
}
