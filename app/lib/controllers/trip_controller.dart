import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../models/trip_models.dart';
import '../services/checklist_template_service.dart';
import '../services/local_storage_service.dart';
import '../services/notification_service.dart';
import '../services/public_api_service.dart';
import '../services/reverse_timeline_engine.dart';
import '../services/travel_document_service.dart';

class TripController extends ChangeNotifier {
  final LocalStorageService _storage = LocalStorageService();
  final PublicApiService apiService = PublicApiService();
  final NotificationService _notifications = NotificationService.instance;

  bool isLoading = true;
  TripPlan? activePlan;
  ReverseSchedule? schedule;
  List<GateCongestion> gateCongestions = [];
  bool simulateSevereCongestion = false;
  int lastScheduledAlertCount = 0;
  DateTime now = DateTime.now();

  Timer? _clockTimer;

  Future<void> initialize() async {
    isLoading = true;
    notifyListeners();

    await _notifications.init();
    final loadedPlan = await _storage.loadTripPlan();

    if (loadedPlan != null) {
      // 기존 저장된 체크리스트에도 최신 외부 링크(유심사 eSIM, 입국신고서 등) 자동 보강
      final hydratedChecklist = ChecklistTemplateService.hydrateLinks(
        existing: loadedPlan.checklist,
        country: loadedPlan.countryTag,
        companion: loadedPlan.companionTag,
        flight: loadedPlan.flight,
      );

      // 최신 Supabase 버스 메타(파싱된 정류장 시간표 · 업데이트 기준일 · 직결 URL)도 병합 갱신
      var updatedOrigin = loadedPlan.origin;
      try {
        final buses = await apiService.getAllAirportBuses();
        final freshStop = buses
            .where(
              (b) =>
                  b.id == loadedPlan.origin.matchedStop.id ||
                  b.busNo.toUpperCase() ==
                      loadedPlan.origin.matchedStop.busNo.toUpperCase(),
            )
            .firstOrNull;
        if (freshStop != null) {
          updatedOrigin = loadedPlan.origin.copyWith(matchedStop: freshStop);
        }
      } catch (_) {}

      activePlan = loadedPlan.copyWith(
        origin: updatedOrigin,
        checklist: hydratedChecklist,
      );
      await _storage.saveTripPlan(activePlan!);

      schedule = ReverseTimelineEngine.calculate(activePlan!);
      await refreshCongestion(notifyIfSevere: false);
      lastScheduledAlertCount = await _notifications.syncScheduledAlerts(
        schedule!,
      );
      await _notifications.updateOngoingLiveStatus(
        plan: activePlan!,
        schedule: schedule!,
        gates: gateCongestions,
      );
    }

    _clockTimer?.cancel();
    int tickCount = 0;
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      now = DateTime.now();
      tickCount++;
      // 1분마다 D-1(출발 24시간 전 이내) 진입 여부를 점검하여 상단바 실시간 브리핑 노출 상태 동기화
      if (tickCount % 60 == 0 && activePlan != null && schedule != null) {
        _notifications.updateOngoingLiveStatus(
          plan: activePlan!,
          schedule: schedule!,
          gates: gateCongestions,
        );
      }
      notifyListeners();
    });

    isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  bool get hasSevereCongestion =>
      gateCongestions.isNotEmpty &&
      gateCongestions.every((g) => g.waitCount >= 200);

  GateCongestion? get bestGate =>
      gateCongestions.where((g) => g.isBestChoice).firstOrNull;

  Future<void> createOrReplacePlan({
    required FlightInfo flight,
    required OriginLocation origin,
    required int arrivalBufferMinutes,
    required TransportMode transportMode,
    required String countryTag,
    required String companionTag,
    String homeAddress = '',
    bool busTimeConfirmed = true,
    String? customBusBoardingHm,
    String? selectedBoardingStopName,
    int? customBusRideMinutes,
  }) async {
    final prev = activePlan;
    final checklist = prev != null
        ? ChecklistTemplateService.mergeForUpdatedPlan(
            existing: prev.checklist,
            country: countryTag,
            companion: companionTag,
            flight: flight,
          )
        : ChecklistTemplateService.generate(
            country: countryTag,
            companion: companionTag,
            flight: flight,
          );

    const defaultAlerts = {
      'd3': true,
      'checkin24h': true,
      'd1Evening': true,
      'flight5h': true,
      'board1h': true,
      'leave15m': true,
      'leaveNow': true,
      'airportArrive': true,
    };

    final plan = TripPlan(
      flight: flight,
      origin: origin,
      arrivalBufferMinutes: arrivalBufferMinutes,
      transportMode: transportMode,
      useEarlySafeBus: prev?.useEarlySafeBus ?? false,
      countryTag: countryTag,
      companionTag: companionTag,
      checklist: checklist,
      alertToggles: prev != null
          ? {...defaultAlerts, ...prev.alertToggles}
          : defaultAlerts,
      ongoingBannerEnabled: prev?.ongoingBannerEnabled ?? true,
      homeAddress: homeAddress.trim().isNotEmpty
          ? homeAddress.trim()
          : (prev?.homeAddress ?? ''),
      busTimeConfirmed: true,
      customBusBoardingHm: customBusBoardingHm,
      selectedBoardingStopName: selectedBoardingStopName,
      customBusRideMinutes: customBusRideMinutes,
      boardingPassImagePath: prev?.boardingPassImagePath,
      entryDocuments: prev?.entryDocuments ?? const [],
    );

    await _notifications.requestPermissions();
    await _applyAndPersist(plan);
    await refreshCongestion(notifyIfSevere: false);
  }

  Future<void> resetTrip() async {
    if (activePlan != null) {
      await TravelDocumentService.deleteLocalFileIfExists(
        activePlan!.boardingPassImagePath,
      );
      for (final doc in activePlan!.entryDocuments) {
        if (!doc.isLink) {
          await TravelDocumentService.deleteLocalFileIfExists(doc.pathOrUrl);
        }
      }
    }
    await _storage.clearTripPlan();
    await _notifications.cancelAll();
    activePlan = null;
    schedule = null;
    gateCongestions = [];
    notifyListeners();
  }

  /// 내 집 위치 또는 탑승 정류장 변경 (공식 정류장 시간표 기준점 업데이트)
  Future<void> updateHomeAndBoardingStop({
    String? homeAddress,
    String? selectedStopName,
    bool clearCustomBoarding = false,
  }) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(
      homeAddress: homeAddress ?? activePlan!.homeAddress,
      selectedBoardingStopName: selectedStopName,
      clearCustomBusBoarding: clearCustomBoarding,
    );
    await _applyAndPersist(updated);
  }
  Future<void> confirmAndApplyBusSchedule({
    OriginLocation? newOrigin,
    bool? useEarlySafeBus,
    String? customBoardingHm,
    bool clearCustomBoarding = false,
    String? selectedStopName,
    bool clearSelectedStop = false,
    int? customRideMinutes,
    bool clearCustomRideMinutes = false,
  }) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(
      origin: newOrigin ?? activePlan!.origin,
      transportMode: TransportMode.bus,
      useEarlySafeBus: useEarlySafeBus ?? activePlan!.useEarlySafeBus,
      busTimeConfirmed: true,
      customBusBoardingHm: customBoardingHm,
      clearCustomBusBoarding: clearCustomBoarding,
      selectedBoardingStopName: selectedStopName,
      clearSelectedBoardingStop: clearSelectedStop,
      customBusRideMinutes: customRideMinutes,
      clearCustomBusRideMinutes: clearCustomRideMinutes,
    );
    await _applyAndPersist(updated);
  }

  /// 항공편 출발 시각·터미널 및 버스 탑승 시각·소요시간·도보시간 직접 수정
  Future<void> updateScheduleOverrides({
    required FlightInfo updatedFlight,
    required int arrivalBufferMinutes,
    required int walkMinutes,
    String? customBusBoardingHm,
    bool clearCustomBusBoarding = false,
    int? customBusRideMinutes,
    bool clearCustomBusRideMinutes = false,
    bool? busTimeConfirmed,
  }) async {
    if (activePlan == null) return;
    final terminalChanged =
        updatedFlight.terminal != activePlan!.flight.terminal;
    final hydratedChecklist = ChecklistTemplateService.hydrateLinks(
      existing: activePlan!.checklist,
      country: activePlan!.countryTag,
      companion: activePlan!.companionTag,
      flight: updatedFlight,
    );

    final updated = activePlan!.copyWith(
      flight: updatedFlight,
      arrivalBufferMinutes: arrivalBufferMinutes,
      origin: activePlan!.origin.copyWith(walkMinutes: walkMinutes),
      checklist: hydratedChecklist,
      customBusBoardingHm: customBusBoardingHm,
      clearCustomBusBoarding: clearCustomBusBoarding,
      customBusRideMinutes: customBusRideMinutes,
      clearCustomBusRideMinutes: clearCustomBusRideMinutes,
      busTimeConfirmed: busTimeConfirmed ?? activePlan!.busTimeConfirmed,
    );
    await _applyAndPersist(updated);
    if (terminalChanged) {
      await refreshCongestion(notifyIfSevere: false);
    }
  }

  Future<void> setUseEarlySafeBus(bool useEarly) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(
      transportMode: TransportMode.bus,
      useEarlySafeBus: useEarly,
      clearCustomBusBoarding: true,
    );
    await _applyAndPersist(updated);
  }

  Future<void> setTransportMode(TransportMode mode) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(transportMode: mode);
    await _applyAndPersist(updated);
  }

  Future<void> changeOriginStop(
    OriginLocation newOrigin, {
    bool confirmed = true,
    String? customBoardingHm,
    String? selectedStopName,
  }) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(
      origin: newOrigin,
      transportMode: TransportMode.bus,
      busTimeConfirmed: confirmed,
      customBusBoardingHm: customBoardingHm,
      clearCustomBusBoarding: customBoardingHm == null,
      selectedBoardingStopName: selectedStopName,
      clearSelectedBoardingStop: selectedStopName == null,
      clearCustomBusRideMinutes: true,
    );
    await _applyAndPersist(updated);
  }

  Future<void> toggleAlert(String alertKey) async {
    if (activePlan == null) return;
    final map = Map<String, bool>.from(activePlan!.alertToggles);
    map[alertKey] = !(map[alertKey] ?? true);
    await _applyAndPersist(activePlan!.copyWith(alertToggles: map));
  }

  Future<void> toggleOngoingBanner(bool enabled) async {
    if (activePlan == null) return;
    await _applyAndPersist(
      activePlan!.copyWith(ongoingBannerEnabled: enabled),
    );
  }

  Future<void> toggleChecklistItem(String itemId) async {
    if (activePlan == null) return;
    final updatedList = activePlan!.checklist.map((item) {
      if (item.id == itemId) {
        return item.copyWith(isDone: !item.isDone);
      }
      return item;
    }).toList();

    activePlan = activePlan!.copyWith(checklist: updatedList);
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> addCustomChecklistItem({
    required String title,
    required ChecklistStage stage,
    String categoryTag = '준비물',
  }) async {
    if (activePlan == null || title.trim().isEmpty) return;
    final cleanTag = categoryTag.trim().isEmpty ? '준비물' : categoryTag.trim();
    final newItem = ChecklistItem(
      id: 'user_${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim(),
      stage: stage,
      tag: cleanTag,
      isCustom: true,
    );
    final updatedList = [newItem, ...activePlan!.checklist];
    activePlan = activePlan!.copyWith(checklist: updatedList);
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> updateCustomChecklistCategory({
    required String itemId,
    required ChecklistStage stage,
    required String categoryTag,
  }) async {
    if (activePlan == null) return;
    final updatedList = activePlan!.checklist.map((item) {
      if (item.id == itemId) {
        return item.copyWith(stage: stage, tag: categoryTag);
      }
      return item;
    }).toList();
    activePlan = activePlan!.copyWith(checklist: updatedList);
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> removeChecklistItem(String itemId) async {
    if (activePlan == null) return;
    final updatedList = activePlan!.checklist
        .where((e) => e.id != itemId)
        .toList();
    activePlan = activePlan!.copyWith(checklist: updatedList);
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 항공기 탑승 단계: 항공권(탑승권) 이미지 & 사전입국신고서(PDF / 이미지 / 링크) 관리
  // ---------------------------------------------------------------------------
  Future<void> saveBoardingPassImage(String savedLocalPath) async {
    if (activePlan == null) return;
    final oldPath = activePlan!.boardingPassImagePath;
    if (oldPath != null && oldPath != savedLocalPath) {
      await TravelDocumentService.deleteLocalFileIfExists(oldPath);
    }
    activePlan = activePlan!.copyWith(boardingPassImagePath: savedLocalPath);
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> removeBoardingPassImage() async {
    if (activePlan == null) return;
    await TravelDocumentService.deleteLocalFileIfExists(
      activePlan!.boardingPassImagePath,
    );
    activePlan = activePlan!.copyWith(clearBoardingPassImage: true);
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> addEntryDocumentFile({
    required String title,
    required String savedLocalPath,
  }) async {
    if (activePlan == null) return;
    final doc = EntryDeclarationDoc(
      id: 'edoc_${DateTime.now().millisecondsSinceEpoch}',
      type: EntryDocType.file,
      title: title.trim().isEmpty ? '사전입국신고서' : title.trim(),
      pathOrUrl: savedLocalPath,
      addedAtIso: DateTime.now().toIso8601String(),
    );
    activePlan = activePlan!.copyWith(
      entryDocuments: [...activePlan!.entryDocuments, doc],
    );
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> addEntryDocumentLink({
    required String title,
    required String url,
  }) async {
    if (activePlan == null || url.trim().isEmpty) return;
    var cleanUrl = url.trim();
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'https://$cleanUrl';
    }
    final doc = EntryDeclarationDoc(
      id: 'elink_${DateTime.now().millisecondsSinceEpoch}',
      type: EntryDocType.link,
      title: title.trim().isEmpty ? '사전입국신고서 링크' : title.trim(),
      pathOrUrl: cleanUrl,
      addedAtIso: DateTime.now().toIso8601String(),
    );
    activePlan = activePlan!.copyWith(
      entryDocuments: [...activePlan!.entryDocuments, doc],
    );
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> removeEntryDocument(String docId) async {
    if (activePlan == null) return;
    final target = activePlan!.entryDocuments
        .where((e) => e.id == docId)
        .firstOrNull;
    if (target != null && !target.isLink) {
      await TravelDocumentService.deleteLocalFileIfExists(target.pathOrUrl);
    }
    activePlan = activePlan!.copyWith(
      entryDocuments: activePlan!.entryDocuments
          .where((e) => e.id != docId)
          .toList(),
    );
    await _storage.saveTripPlan(activePlan!);
    notifyListeners();
  }

  Future<void> refreshCongestion({
    bool? forceSimulateSevere,
    bool notifyIfSevere = true,
  }) async {
    if (activePlan == null) return;
    if (forceSimulateSevere != null) {
      simulateSevereCongestion = forceSimulateSevere;
    }

    gateCongestions = await apiService.fetchGateCongestions(
      terminal: activePlan!.flight.terminal,
      simulateSevere: simulateSevereCongestion,
    );

    if (schedule != null) {
      await _notifications.updateOngoingLiveStatus(
        plan: activePlan!,
        schedule: schedule!,
        gates: gateCongestions,
      );

      if (notifyIfSevere &&
          hasSevereCongestion &&
          !activePlan!.useEarlySafeBus) {
        final earlyFmt = DateFormat('HH:mm').format(schedule!.earlyBusBoarding);
        await _notifications.showInstantAlert(
          id: 950,
          title: '⚠️ 인천공항 ${activePlan!.flight.terminal.code} 출국장 매우 혼잡!',
          body: '대기 인원이 많습니다. 한 대 앞선 $earlyFmt 공항버스로 일정을 앞당기는 것을 추천합니다.',
        );
      }
    }

    notifyListeners();
  }

  Future<void> sendSampleNotification(ScheduledAlertItem alert) async {
    await _notifications.requestPermissions();
    await _notifications.showInstantAlert(
      id: 990 + (alert.id % 10),
      title: alert.title,
      body: alert.body,
    );
  }

  Future<void> _applyAndPersist(TripPlan plan) async {
    activePlan = plan;
    schedule = ReverseTimelineEngine.calculate(plan);
    await _storage.saveTripPlan(plan);
    lastScheduledAlertCount = await _notifications.syncScheduledAlerts(
      schedule!,
    );
    await _notifications.updateOngoingLiveStatus(
      plan: plan,
      schedule: schedule!,
      gates: gateCongestions,
    );
    notifyListeners();
  }
}
