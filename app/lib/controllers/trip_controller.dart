import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../models/trip_models.dart';
import '../services/checklist_template_service.dart';
import '../services/local_storage_service.dart';
import '../services/notification_service.dart';
import '../services/public_api_service.dart';
import '../services/reverse_timeline_engine.dart';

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
      );
      activePlan = loadedPlan.copyWith(checklist: hydratedChecklist);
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
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      now = DateTime.now();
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
  }) async {
    final checklist = ChecklistTemplateService.generate(
      country: countryTag,
      companion: companionTag,
    );

    final plan = TripPlan(
      flight: flight,
      origin: origin,
      arrivalBufferMinutes: arrivalBufferMinutes,
      transportMode: transportMode,
      useEarlySafeBus: false,
      countryTag: countryTag,
      companionTag: companionTag,
      checklist: checklist,
      alertToggles: const {
        'd3': true,
        'checkin24h': true,
        'flight5h': true,
        'board1h': true,
        'leave15m': true,
        'leaveNow': true,
        'airportArrive': true,
      },
      ongoingBannerEnabled: true,
    );

    await _notifications.requestPermissions();
    await _applyAndPersist(plan);
    await refreshCongestion(notifyIfSevere: false);
  }

  Future<void> resetTrip() async {
    await _storage.clearTripPlan();
    await _notifications.cancelAll();
    activePlan = null;
    schedule = null;
    gateCongestions = [];
    notifyListeners();
  }

  Future<void> setUseEarlySafeBus(bool useEarly) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(
      transportMode: TransportMode.bus,
      useEarlySafeBus: useEarly,
    );
    await _applyAndPersist(updated);
  }

  Future<void> setTransportMode(TransportMode mode) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(transportMode: mode);
    await _applyAndPersist(updated);
  }

  Future<void> changeOriginStop(OriginLocation newOrigin) async {
    if (activePlan == null) return;
    final updated = activePlan!.copyWith(
      origin: newOrigin,
      transportMode: TransportMode.bus,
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
  }) async {
    if (activePlan == null || title.trim().isEmpty) return;
    final newItem = ChecklistItem(
      id: 'user_${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim(),
      stage: stage,
      tag: '내 추가 항목',
      isCustom: true,
    );
    final updatedList = [newItem, ...activePlan!.checklist];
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

      if (notifyIfSevere && hasSevereCongestion && !activePlan!.useEarlySafeBus) {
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
