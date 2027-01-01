import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/trip_models.dart';
import 'native_surface_service.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._();
  NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const int ongoingNotificationId = 900;
  static const List<int> scheduledAlertIds = [
    101,
    102,
    108,
    103,
    104,
    105,
    106,
    107,
  ];

  Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
    } catch (_) {
      // 기본 로컬 타임존 유지
    }

    if (kIsWeb) {
      _initialized = true;
      return;
    }

    const androidSettings = AndroidInitializationSettings('@drawable/ic_stat_airport');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    try {
      await _plugin.initialize(settings: initSettings);
    } catch (_) {
      // 테스트 환경 등 네이티브 플러그인 미연결 시 무시
    }
    _initialized = true;
  }

  Future<void> requestPermissions() async {
    if (kIsWeb) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidImpl = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await androidImpl?.requestNotificationsPermission();
        await androidImpl?.requestExactAlarmsPermission();
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosImpl = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        await iosImpl?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
    } catch (_) {}
  }

  /// 역산 타임라인 기반 7단계 시점별 로컬 알림 예약 동기화
  Future<int> syncScheduledAlerts(ReverseSchedule schedule) async {
    await init();
    if (kIsWeb) return 0;

    // 기존 알림 취소
    for (final id in scheduledAlertIds) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {}
    }

    final now = DateTime.now();
    int scheduledCount = 0;

    const androidDetails = AndroidNotificationDetails(
      'way_to_airport_alerts',
      '출국 타임라인 알림',
      channelDescription: '공항버스 탑승, 집 출발, 체크인 등 시점별 출국 액션 알림',
      importance: Importance.max,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    for (final alert in schedule.alerts) {
      if (!alert.enabled) continue;
      if (!alert.scheduledAt.isAfter(now)) continue;

      final tzTime = tz.TZDateTime.from(alert.scheduledAt, tz.local);
      try {
        await _plugin.zonedSchedule(
          id: alert.id,
          title: alert.title,
          body: alert.body,
          scheduledDate: tzTime,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
        scheduledCount++;
      } catch (_) {
        // Exact alarm 권한 미허용 단말을 위한 폴백
        try {
          await _plugin.zonedSchedule(
            id: alert.id,
            title: alert.title,
            body: alert.body,
            scheduledDate: tzTime,
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
          scheduledCount++;
        } catch (_) {}
      }
    }

    return scheduledCount;
  }

  /// 안드로이드 잠금화면 & 상단바 실시간 진행 고정 알림
  /// 출국이 며칠 남았을 때는 상태바에 계속 남아있지 않도록 비워두고,
  /// 여행 전날(출발 24시간 전 이내)부터 이륙 시점까지만 시간 단위 실시간 브리핑을 표시합니다.
  Future<void> updateOngoingLiveStatus({
    required TripPlan plan,
    required ReverseSchedule schedule,
    required List<GateCongestion> gates,
  }) async {
    await init();
    if (kIsWeb) return;

    // Android는 NativeSurfaceService를 통해 Android 16 ProgressStyle 실시간 진행 알림(출발 6시간 전~이륙)
    // 및 D-1 상단바 브리핑 + [탑승권·QR 열기] 액션 버튼과 Glance 4x2 홈 위젯을 일괄 동기화합니다.
    if (defaultTargetPlatform == TargetPlatform.android) {
      await NativeSurfaceService.instance.syncSurfaces(
        plan: plan,
        schedule: schedule,
        gates: gates,
      );
      return;
    }

    final now = DateTime.now();
    final untilFlight = schedule.flightDeparture.difference(now);
    final withinDayBeforeWindow =
        !untilFlight.isNegative && untilFlight <= const Duration(hours: 24);

    if (!plan.ongoingBannerEnabled || !withinDayBeforeWindow) {
      try {
        await _plugin.cancel(id: ongoingNotificationId);
      } catch (_) {}
      return;
    }
    final fmt = DateFormat('HH:mm');
    final stop = plan.origin.matchedStop;
    final bestGate = gates.where((g) => g.isBestChoice).firstOrNull;
    final gateText = bestGate != null
        ? '추천 ${bestGate.gateName}(${bestGate.level})'
        : '인천공항 ${plan.flight.terminal.code}';

    String stageTitle;
    String stageBody;
    int progressStep;

    if (now.isBefore(schedule.leaveHomeTime)) {
      final diff = schedule.leaveHomeTime.difference(now);
      final remainText = diff.inHours > 0
          ? '${diff.inHours}시간 ${diff.inMinutes % 60}분 전'
          : '${diff.inMinutes.clamp(0, 59)}분 전';
      stageTitle = '🏠 ${fmt.format(schedule.leaveHomeTime)} 집 출발 ($remainText)';
      stageBody = plan.transportMode == TransportMode.bus
          ? '${fmt.format(schedule.activeBoardingTime)} ${stop.busNo}번 탑승 · $gateText'
          : '${fmt.format(schedule.activeBoardingTime)} ${stop.subwayStation} 탑승 · $gateText';
      progressStep = 1;
    } else if (now.isBefore(schedule.activeBoardingTime)) {
      stageTitle = '🏃 정류장 이동 중 · ${fmt.format(schedule.activeBoardingTime)} 탑승';
      stageBody =
          '${plan.transportMode == TransportMode.bus ? stop.stationName : stop.subwayStation} · 여권 실물 확인!';
      progressStep = 2;
    } else if (now.isBefore(schedule.activeAirportArrival)) {
      stageTitle =
          '🚌 공항 이동 중 · ${fmt.format(schedule.activeAirportArrival)} 도착 예정';
      stageBody = '${plan.flight.flightId} (${fmt.format(schedule.flightDeparture)}) · $gateText';
      progressStep = 3;
    } else {
      stageTitle =
          '✈️ 인천공항 ${plan.flight.terminal.code} · ${fmt.format(schedule.flightDeparture)} 이륙';
      stageBody = '카운터 ${plan.flight.checkinCounter} · $gateText';
      progressStep = 4;
    }

    final androidDetails = AndroidNotificationDetails(
      'way_to_airport_live_ongoing',
      '잠금화면 실시간 출국 브리핑',
      channelDescription: '출국 당일 잠금화면과 상단바에서 다음 행동 시간을 상시 안내합니다.',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      showProgress: true,
      maxProgress: 4,
      progress: progressStep,
      visibility: NotificationVisibility.public,
      subText: '${plan.flight.flightId} · ${plan.flight.terminal.code}',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: false,
      presentSound: false,
    );

    try {
      await _plugin.show(
        id: ongoingNotificationId,
        title: stageTitle,
        body: stageBody,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        ),
      );
    } catch (_) {}
  }

  /// 실시간 출국장 혼잡 경보 즉시 알림 발송
  Future<void> showInstantAlert({
    required int id,
    required String title,
    required String body,
  }) async {
    await init();
    if (kIsWeb) return;

    const androidDetails = AndroidNotificationDetails(
      'way_to_airport_congestion_alert',
      '출국장 혼잡 경보 알림',
      channelDescription: '인천공항 출국장이 매우 혼잡할 때 조기 출발을 안내합니다.',
      importance: Importance.max,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
    );

    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        ),
      );
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    await init();
    if (kIsWeb) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
    await NativeSurfaceService.instance.clearSurfaces();
  }
}
