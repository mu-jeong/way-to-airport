import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/trip_models.dart';

enum NativeSurfaceDestination {
  timeline('timeline'),
  checklist('checklist'),
  vault('vault');

  final String code;
  const NativeSurfaceDestination(this.code);

  static NativeSurfaceDestination? fromCode(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'timeline':
        return NativeSurfaceDestination.timeline;
      case 'checklist':
        return NativeSurfaceDestination.checklist;
      case 'vault':
        return NativeSurfaceDestination.vault;
      default:
        return null;
    }
  }
}

/// Android 16 Notification.ProgressStyle 실시간 브리핑 및
/// Jetpack Glance 4x2 홈 위젯과 FlutterSharedPreferences 데이터를 동기화하고
/// 원탭 딥링크(체크리스트 / 탑승권 보관함) 라우팅을 중재하는 브리지 서비스
class NativeSurfaceService {
  static final NativeSurfaceService instance = NativeSurfaceService._();
  NativeSurfaceService._();

  static const String channelName = 'com.waytoairport/native_surfaces';
  static const String navigationChannelName =
      'com.waytoairport/native_navigation';
  static const String snapshotPrefsKey = 'way_to_airport_surface_snapshot_v1';

  final MethodChannel _channel = const MethodChannel(channelName);
  final MethodChannel _navChannel = const MethodChannel(navigationChannelName);
  final StreamController<NativeSurfaceDestination> _routeController =
      StreamController<NativeSurfaceDestination>.broadcast();

  bool _handlerInstalled = false;

  bool get _isFlutterTestRuntime =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Stream<NativeSurfaceDestination> get routeStream => _routeController.stream;

  void ensureInitialized() {
    if (_handlerInstalled || kIsWeb) return;
    _handlerInstalled = true;
    _navChannel.setMethodCallHandler((call) async {
      if (call.method == 'onNavigateRoute') {
        final routeCode = call.arguments as String?;
        final dest = NativeSurfaceDestination.fromCode(routeCode);
        if (dest != null) {
          _routeController.add(dest);
        }
      }
      return null;
    });
  }

  /// 위젯 또는 잠금화면 진행형 알림 액션 버튼으로 앱을 처음 실행했을 때 초기 목적지를 소비합니다.
  Future<NativeSurfaceDestination?> consumeInitialRoute() async {
    ensureInitialized();
    if (kIsWeb ||
        _isFlutterTestRuntime ||
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final raw = await _channel.invokeMethod<String>('consumeInitialRoute');
      return NativeSurfaceDestination.fromCode(raw);
    } catch (_) {
      return null;
    }
  }

  /// 테스트나 UI에서 직접 네이티브 라우트 이벤트를 시뮬레이션할 때 사용합니다.
  @visibleForTesting
  void emitRouteForTesting(NativeSurfaceDestination destination) {
    _routeController.add(destination);
  }

  static Map<String, dynamic> buildSnapshotMap({
    required TripPlan plan,
    required ReverseSchedule schedule,
    List<GateCongestion> gates = const [],
    DateTime? referenceTime,
  }) {
    final hm = DateFormat('HH:mm');
    final stop = plan.origin.matchedStop;
    final isBus = plan.transportMode == TransportMode.bus;

    final bpPath = plan.boardingPassImagePath;
    final hasBpFile =
        bpPath != null && bpPath.trim().isNotEmpty && File(bpPath).existsSync();
    final undoneChecklistCount =
        plan.checklist.where((item) => !item.isDone).length;
    final bestGate = gates.where((g) => g.isBestChoice).firstOrNull;
    final bestGateText = bestGate != null
        ? '추천 ${bestGate.gateName}(${bestGate.level})'
        : '인천공항 ${plan.flight.terminal.code}';

    // 버스 모드 기본 상태에서는 권장 배차(recBus)를, 여유 배차·직접 지정·전철 모드에서는 선택된 탑승 시각을 함께 보존
    final primaryBoardingDt =
        isBus && !schedule.isCustomBusTimeActive && !plan.useEarlySafeBus
        ? schedule.recommendedBusBoarding
        : schedule.activeBoardingTime;

    final effectiveSubwayStation = schedule.effectiveSubwayStationName;
    final transportShortLabel = isBus
        ? '${stop.busNo}번 버스'
        : '$effectiveSubwayStation 전철';
    final transportActionLabel = isBus ? '공항버스 탑승' : '공항철도 탑승';
    final boardingStopName = isBus
        ? (plan.selectedBoardingStopName ??
              schedule.matchedOfficialStopName ??
              stop.stationName)
        : effectiveSubwayStation;

    final leaveHm = hm.format(schedule.leaveHomeTime);
    final recBusHm = hm.format(schedule.recommendedBusBoarding);
    final activeBoardingHm = hm.format(primaryBoardingDt);

    return <String, dynamic>{
      'version': 1,
      'hasActivePlan': true,
      'ongoingBannerEnabled': plan.ongoingBannerEnabled,
      'flightId': plan.flight.flightId,
      'airline': plan.flight.airline,
      'destination': plan.flight.destination,
      'terminalCode': plan.flight.terminal.code,
      'checkinCounter': plan.flight.checkinCounter,
      'gate': plan.flight.gate,
      'transportMode': plan.transportMode.name,
      'busNo': stop.busNo,
      'subwayStation': stop.subwayStation,
      'boardingStopName': boardingStopName,
      'transportShortLabel': transportShortLabel,
      'transportActionLabel': transportActionLabel,
      // ReverseTimelineEngine 산출 4개 핵심 마일스톤 + 이륙 시각
      'startPrepMs': schedule.startPrepTime.millisecondsSinceEpoch,
      'leaveHomeMs': schedule.leaveHomeTime.millisecondsSinceEpoch,
      'recBusMs': schedule.recommendedBusBoarding.millisecondsSinceEpoch,
      'activeBoardingMs': primaryBoardingDt.millisecondsSinceEpoch,
      'targetArrivalMs': schedule.targetAirportArrival.millisecondsSinceEpoch,
      'activeArrivalMs': schedule.activeAirportArrival.millisecondsSinceEpoch,
      'flightDepartureMs': schedule.flightDeparture.millisecondsSinceEpoch,
      'startPrepHm': hm.format(schedule.startPrepTime),
      'leaveHomeHm': leaveHm,
      'recBusHm': recBusHm,
      'activeBoardingHm': activeBoardingHm,
      'targetArrivalHm': hm.format(schedule.targetAirportArrival),
      'flightDepartureHm': hm.format(schedule.flightDeparture),
      'widgetScheduleSummary':
          '$leaveHm 집 출발 · $transportShortLabel $activeBoardingHm',
      'undoneChecklistCount': undoneChecklistCount,
      'totalChecklistCount': plan.checklist.length,
      'hasBoardingPass': hasBpFile,
      'entryDocCount': plan.entryDocuments.length,
      'vaultDocCount': (hasBpFile ? 1 : 0) + plan.entryDocuments.length,
      'bestGateText': bestGateText,
      'updatedAtMs': (referenceTime ?? DateTime.now()).millisecondsSinceEpoch,
    };
  }

  /// FlutterSharedPreferences.xml에 최신 역산 타임라인 스냅샷을 기록하고
  /// Android GlanceAppWidget.updateAll() 및 ProgressStyle 실시간 알림을 즉시 갱신합니다.
  Future<void> syncSurfaces({
    required TripPlan? plan,
    required ReverseSchedule? schedule,
    List<GateCongestion> gates = const [],
  }) async {
    ensureInitialized();
    final prefs = await SharedPreferences.getInstance();
    if (plan == null || schedule == null) {
      await prefs.remove(snapshotPrefsKey);
    } else {
      final payload = buildSnapshotMap(
        plan: plan,
        schedule: schedule,
        gates: gates,
      );
      await prefs.setString(snapshotPrefsKey, jsonEncode(payload));
    }

    if (kIsWeb ||
        _isFlutterTestRuntime ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('syncSurfaces');
    } catch (_) {
      // 단위/위젯 테스트 환경에서 네이티브 채널이 연결되지 않은 경우 안전하게 무시
    }
  }

  Future<void> clearSurfaces() async {
    await syncSurfaces(plan: null, schedule: null);
  }
}
