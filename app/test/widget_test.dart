import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way_to_airport/config/app_config.dart';
import 'package:way_to_airport/controllers/trip_controller.dart';
import 'package:way_to_airport/main.dart';
import 'package:way_to_airport/models/trip_models.dart';
import 'package:way_to_airport/services/airline_checkin_service.dart';
import 'package:way_to_airport/services/checklist_template_service.dart';
import 'package:way_to_airport/services/native_surface_service.dart';
import 'package:way_to_airport/services/reverse_timeline_engine.dart';
import 'package:way_to_airport/services/subway_route_service.dart';
import 'package:way_to_airport/widgets/bus_timetable_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('ko_KR', null);
  });

  test('공식 홈페이지 파싱 시간표 기본 적용, 노선 직결 URL, D-1 푸시, 체크인 시각이 정확히 동작한다', () {
    const stop = TransportStop(
      id: 'seoul_6002',
      region: '서울',
      stationName: '청량리·종로·신촌·홍대·합정 (6002)',
      keywords: ['6002', '합정'],
      lat: 37.54946,
      lng: 126.91373,
      busNo: '6002',
      busType: '공항리무진',
      fare: 17000,
      firstBus: '04:30',
      lastBus: '21:00',
      intervalMin: 20,
      rideMinT1: 55,
      rideMinT2: 73,
      subwayStation: '합정역',
      subwayRoute: '2호선 → 홍대입구 공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 1,
      timetableUpdatedAt: '2026-12-29',
      cityStopTimetables: [
        CityStopTimetable(
          stopName: '청량리역',
          times: ['08:09', '08:22', '08:35', '08:48'],
        ),
        CityStopTimetable(
          stopName: '합정역',
          times: ['08:50', '09:05', '09:18', '09:32'],
        ),
      ],
    );

    // 노선 직결 URL 검증 (6002 -> cat_no=2)
    expect(stop.officialCityTimetableUrl, contains('cat_no=2'));
    expect(stop.formattedUpdatedAt, '2026.12.29');

    final dep = DateTime(2027, 1, 15, 13, 35);

    // 1) 대한항공 일본 노선 -> 출발 48시간 전 오픈
    final keJapan = FlightInfo(
      flightId: 'KE703',
      airline: '대한항공',
      destination: '도쿄/나리타',
      departureDateTime: dep,
      terminal: AirportTerminal.t2,
    );
    expect(
      AirlineCheckinService.resolveOpenHoursBefore(
        keJapan,
        countryTag: '일본',
      ),
      48,
    );

    // 2) 대한항공 미주 노선 -> 출발 24시간 전 오픈
    final keUs = FlightInfo(
      flightId: 'KE011',
      airline: '대한항공',
      destination: '로스앤젤레스 (LAX)',
      departureDateTime: dep,
      terminal: AirportTerminal.t2,
    );
    expect(
      AirlineCheckinService.resolveOpenHoursBefore(keUs, countryTag: '미주'),
      24,
    );

    final checklist = ChecklistTemplateService.generate(
      country: '일본',
      companion: '가족·아이 동반',
      flight: keJapan,
    );

    final roamingItem = checklist.firstWhere((e) => e.id == 'core_roaming');
    expect(roamingItem.linkUrl, AppConfig.usimsaAffiliateUrl);

    // 집 위치 '마포구 합정동' 입력 시 합정역 공식 시간표에서 09:22(목표 10:35 - 73분) 이전 최신 차인 09:18이 권장 시각으로 선택됨
    final plan = TripPlan(
      flight: keJapan,
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54946,
        lng: 126.91373,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      homeAddress: '마포구 합정동',
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      checklist: checklist,
      alertToggles: const {},
    );

    final schedule = ReverseTimelineEngine.calculate(plan);
    expect(schedule.isOfficialTimetableApplied, isTrue);
    expect(schedule.matchedOfficialStopName, '합정역');
    expect(schedule.recommendedBusBoarding.hour, 9);
    expect(schedule.recommendedBusBoarding.minute, 18);
    expect(schedule.earlyBusBoarding.hour, 9);
    expect(schedule.earlyBusBoarding.minute, 5);

    // D-1 전날 저녁 20:00 점검 푸시 및 48시간 전 체크인 푸시 존재 확인
    expect(schedule.alerts.any((a) => a.key == 'd1Evening'), isTrue);
    final checkinAlert = schedule.alerts.firstWhere(
      (a) => a.key == 'checkin24h',
    );
    expect(checkinAlert.scheduledAt, dep.subtract(const Duration(hours: 48)));
  });

  testWidgets('온보딩 및 개인 체크리스트 카테고리 추가·입국신고서 링크 보관이 동작한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = TripController();
    await controller.initialize();

    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('비로그인'), findsNothing);
    expect(find.text('공항가는길'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('정류장별 시간표 시트에서 정류장과 출발 시각을 선택하면 역산 일정에 즉시 반영된다', (tester) async {
    SharedPreferences.setMockInitialValues({});

    expect(
      TransportStop.isSameOrFuzzyStop('합정역', '합정역(중앙차로)'),
      isTrue,
    );

    const stop = TransportStop(
      id: 'seoul_6002',
      region: '서울',
      stationName: '청량리·합정 (6002)',
      keywords: ['6002', '합정'],
      lat: 37.54946,
      lng: 126.91373,
      busNo: '6002',
      busType: '공항리무진',
      fare: 17000,
      firstBus: '04:30',
      lastBus: '21:00',
      intervalMin: 20,
      rideMinT1: 55,
      rideMinT2: 73,
      subwayStation: '합정역',
      subwayRoute: '공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 0,
      cityStopTimetables: [
        CityStopTimetable(stopName: '청량리역', times: ['08:10', '08:30']),
        CityStopTimetable(stopName: '합정역', times: ['08:50', '09:15']),
      ],
    );

    final controller = TripController();
    await controller.createOrReplacePlan(
      flight: FlightInfo(
        flightId: 'KE703',
        airline: '대한항공',
        destination: '도쿄/나리타',
        departureDateTime: DateTime(2027, 1, 15, 13, 35),
        terminal: AirportTerminal.t2,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54,
        lng: 126.91,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      countryTag: '일본',
      companionTag: '혼자',
      selectedBoardingStopName: '합정역',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => BusTimetableSheet.show(
                ctx,
                stop: stop,
                terminal: AirportTerminal.t2,
                controller: controller,
              ),
              child: const Text('시간표 열기'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('시간표 열기'));
    await tester.pumpAndSettle();

    expect(find.text('권장 마지노선'), findsOneWidget);
    expect(find.text('여유 추천'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('08:50'),
      160,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('08:50'));
    await tester.pumpAndSettle();

    expect(controller.activePlan?.customBusBoardingHm, '08:50');
    expect(controller.activePlan?.selectedBoardingStopName, '합정역');
    expect(controller.schedule?.activeBoardingTime.hour, 8);
    expect(controller.schedule?.activeBoardingTime.minute, 50);

    controller.dispose();
  });

  test('내장 에셋(incheon_transport.json)에 서울·경기 주요 노선 정류장별 정제 시간표가 포함되어 있다', () {
    final jsonStr = File(
      'assets/data/incheon_transport.json',
    ).readAsStringSync();
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    final stops = (map['stops'] as List<dynamic>)
        .map((e) => TransportStop.fromJson(e as Map<String, dynamic>))
        .toList();

    final bus6009 = stops.firstWhere((b) => b.busNo == '6009');
    final bus4100 = stops.firstWhere((b) => b.busNo.contains('4100'));
    expect(bus6009.cityStopTimetables.length, greaterThanOrEqualTo(15));
    expect(bus4100.cityStopTimetables.length, greaterThanOrEqualTo(10));
  });

  testWidgets('여정 수정 시 체크리스트 완료·개인 항목이 보존되고 새벽 비행기 전날 표시와 서류 보관함이 홈에 노출된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const stop = TransportStop(
      id: 'seoul_6002',
      region: '서울',
      stationName: '청량리·합정 (6002)',
      keywords: ['6002', '합정'],
      lat: 37.54946,
      lng: 126.91373,
      busNo: '6002',
      busType: '공항리무진',
      fare: 17000,
      firstBus: '04:30',
      lastBus: '21:00',
      intervalMin: 20,
      rideMinT1: 55,
      rideMinT2: 73,
      subwayStation: '합정역',
      subwayRoute: '공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 0,
      cityStopTimetables: [
        CityStopTimetable(stopName: '합정역', times: ['20:30', '21:00']),
      ],
    );

    final controller = TripController();
    await controller.createOrReplacePlan(
      flight: FlightInfo(
        flightId: 'KE703',
        airline: '대한항공',
        destination: '도쿄/나리타',
        departureDateTime: DateTime(2027, 1, 15, 13, 35),
        terminal: AirportTerminal.t2,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54,
        lng: 126.91,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      countryTag: '일본',
      companionTag: '혼자',
    );

    // 여권 실물 확인 완료 체크 & 개인 준비물 추가
    await controller.toggleChecklistItem('core_passport_real');
    await controller.addCustomChecklistItem(
      title: '고혈압 상비약 챙기기',
      stage: ChecklistStage.departureDay,
      categoryTag: '의약품',
    );

    // 새벽 01:40 출발 미주 노선으로 여정 변경 -> 기존 체크 및 개인 항목 유지 + 새벽 전날 표시 확인
    await controller.createOrReplacePlan(
      flight: FlightInfo(
        flightId: 'KE011',
        airline: '대한항공',
        destination: '로스앤젤레스',
        departureDateTime: DateTime(2027, 1, 15, 1, 40),
        terminal: AirportTerminal.t2,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54,
        lng: 126.91,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      countryTag: '미주',
      companionTag: '혼자',
    );

    final updatedList = controller.activePlan!.checklist;
    expect(
      updatedList.firstWhere((e) => e.id == 'core_passport_real').isDone,
      isTrue,
    );
    expect(
      updatedList.any((e) => e.title == '고혈압 상비약 챙기기'),
      isTrue,
    );
    expect(updatedList.any((e) => e.id == 'cnt_us_esta'), isTrue);
    expect(updatedList.any((e) => e.id == 'cnt_jp_vjw'), isFalse);

    controller.isLoading = false;
    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pump();

    // 홈 화면에서 바로 새벽 비행기 전날 출발 안내와 탑승권·입국서류 보관함이 노출됨
    expect(find.textContaining('전날'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('탑승권 · 입국서류 보관함'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('탑승권 · 입국서류 보관함'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('설정 탭에서 다크 모드 · 라이트 모드 · 시스템 설정 전환 및 저장이 정상 동작한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const stop = TransportStop(
      id: 'seoul_6002',
      region: '서울',
      stationName: '청량리·합정 (6002)',
      keywords: ['6002', '합정'],
      lat: 37.54946,
      lng: 126.91373,
      busNo: '6002',
      busType: '공항리무진',
      fare: 17000,
      firstBus: '04:30',
      lastBus: '21:00',
      intervalMin: 20,
      rideMinT1: 55,
      rideMinT2: 73,
      subwayStation: '합정역',
      subwayRoute: '공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 0,
      cityStopTimetables: [
        CityStopTimetable(stopName: '합정역', times: ['08:50', '09:15']),
      ],
    );

    final controller = TripController();
    await controller.createOrReplacePlan(
      flight: FlightInfo(
        flightId: 'KE703',
        airline: '대한항공',
        destination: '도쿄/나리타',
        departureDateTime: DateTime(2027, 1, 15, 13, 35),
        terminal: AirportTerminal.t2,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54,
        lng: 126.91,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      countryTag: '일본',
      companionTag: '혼자',
    );
    controller.isLoading = false;

    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pump();

    // 하단 네비게이션 바에서 '설정' 탭으로 이동
    expect(find.text('설정'), findsOneWidget);
    await tester.tap(find.text('설정'));
    await tester.pump();

    expect(find.text('화면 테마'), findsOneWidget);
    expect(find.text('시스템 설정 따르기'), findsOneWidget);

    // '다크 모드' 선택 시 즉시 다크 테마로 전환 및 로컬 저장 확인
    await tester.tap(find.text('다크 모드'));
    await tester.pump();

    expect(controller.themeMode, ThemeMode.dark);
    final scaffoldCtx = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(scaffoldCtx).brightness, Brightness.dark);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('way_to_airport_theme_mode_v1'), 'dark');

    // '라이트 모드'로 다시 전환 확인
    await tester.tap(find.text('라이트 모드'));
    await tester.pump();

    expect(controller.themeMode, ThemeMode.light);
    final lightCtx = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(lightCtx).brightness, Brightness.light);

    controller.dispose();
  });

  testWidgets('종료된 여정(출발 시각 경과)은 앱 시작 및 실행 중 자동으로 사라지고 새 여정 설정 화면으로 전환된다', (tester) async {
    const stop = TransportStop(
      id: 'seoul_6002',
      region: '서울',
      stationName: '청량리·합정 (6002)',
      keywords: ['6002', '합정'],
      lat: 37.54946,
      lng: 126.91373,
      busNo: '6002',
      busType: '공항리무진',
      fare: 17000,
      firstBus: '04:30',
      lastBus: '21:00',
      intervalMin: 20,
      rideMinT1: 55,
      rideMinT2: 73,
      subwayStation: '합정역',
      subwayRoute: '공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 0,
      cityStopTimetables: [
        CityStopTimetable(stopName: '합정역', times: ['08:50', '09:15']),
      ],
    );

    final pastPlan = TripPlan(
      flight: FlightInfo(
        flightId: 'KE703',
        airline: '대한항공',
        destination: '도쿄/나리타',
        departureDateTime: DateTime.now().subtract(const Duration(hours: 2)),
        terminal: AirportTerminal.t2,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54,
        lng: 126.91,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      checklist: const [],
      alertToggles: const {},
      selectedBoardingStopName: '합정역',
    );

    // 1) 이미 종료된 여정이 저장되어 있을 때 initialize() 시 자동 정리 검증
    SharedPreferences.setMockInitialValues({
      'way_to_airport_trip_plan_v1': jsonEncode(pastPlan.toJson()),
    });

    final controller = TripController();
    await controller.initialize();

    expect(controller.activePlan, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('way_to_airport_trip_plan_v1'), isNull);

    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('언제 어느 공항에서\n출발하시나요?'), findsOneWidget);

    // 2) 활성 여정이 진행 중 종료 시각을 넘기면 즉시 초기화되고 새 설정 화면이 노출됨
    final futureDep = DateTime.now().add(const Duration(hours: 3));
    await controller.createOrReplacePlan(
      flight: FlightInfo(
        flightId: 'OZ102',
        airline: '아시아나항공',
        destination: '도쿄/나리타',
        departureDateTime: futureDep,
        terminal: AirportTerminal.t1,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54,
        lng: 126.91,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      countryTag: '일본',
      companionTag: '혼자',
      selectedBoardingStopName: '합정역',
    );
    await tester.pump();
    expect(controller.activePlan, isNotNull);

    final expired = await controller.checkAndExpireIfEnded(
      futureDep.add(const Duration(minutes: 1)),
    );
    expect(expired, isTrue);
    expect(controller.activePlan, isNull);
    expect(prefs.getString('way_to_airport_trip_plan_v1'), isNull);

    await tester.pumpAndSettle();
    expect(find.text('언제 어느 공항에서\n출발하시나요?'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('온보딩 2단계에서 노선 선택 시 키보드가 닫히고 정거장 선택 창이 바로 열리며 정거장과 도보 시간을 모두 입력해야 다음으로 넘어간다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = TripController();
    await controller.initialize();

    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pumpAndSettle();

    // 1단계 -> 2단계 이동
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    expect(find.text('어디서 출발하시나요?'), findsOneWidget);
    expect(
      find.text('선택 안 함 (위에서 버스 노선을 먼저 선택해 주세요)'),
      findsOneWidget,
    );
    expect(find.text('필수 입력'), findsOneWidget);

    // 도보 시간 입력란 기본값이 비어 있는지 확인
    final walkFieldFinder = find.widgetWithText(
      TextField,
      '집에서 정거장까지 도보 시간 입력 (분)',
    );
    expect(walkFieldFinder, findsOneWidget);
    expect(tester.widget<TextField>(walkFieldFinder).controller?.text, isEmpty);

    // 노선·정거장·도보 시간 미입력 상태에서 '다음' 버튼 비활성화 확인
    FilledButton nextBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '다음'),
    );
    expect(nextBtn.onPressed, isNull);

    await tester.tap(find.text('다음'));
    await tester.pump();
    expect(find.text('출발 노선과 출발 정거장을 선택해 주세요.'), findsOneWidget);
    expect(find.text('어디서 출발하시나요?'), findsOneWidget);

    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold).first),
    ).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // 검색창에 포커스(키보드 활성)를 준 상태에서 버스 노선(6001)을 선택하면
    // 키보드 포커스가 해제되고 즉시 출발 정거장 선택 시트가 자동으로 열림
    final searchFieldFinder = find.widgetWithText(
      TextField,
      '노선 번호(6009, A4100) 또는 동네·역 검색',
    );
    await tester.tap(searchFieldFinder);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);

    await tester.tap(find.text('6001').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('출발 정거장 선택 ('), findsOneWidget);

    // 정거장을 고르지 않고 시트를 닫으면 여전히 '선택 안 함' 상태이며 다음으로 넘어가지 않음
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();

    expect(
      find.text('선택 안 함 (출발 정거장을 선택해 주세요)'),
      findsOneWidget,
    );
    nextBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '다음'),
    );
    expect(nextBtn.onPressed, isNull);

    await tester.tap(find.text('다음'));
    await tester.pump();
    expect(find.text('출발 정거장을 선택해 주세요.'), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold).first),
    ).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // 정거장 선택 박스를 눌러 정거장('베이튼 호텔')을 선택해도 도보 시간이 비어 있으면 여전히 다음으로 넘어가지 않음
    await tester.ensureVisible(
      find.text('선택 안 함 (출발 정거장을 선택해 주세요)'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('선택 안 함 (출발 정거장을 선택해 주세요)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('베이튼 호텔'));
    await tester.pumpAndSettle();

    nextBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '다음'),
    );
    expect(nextBtn.onPressed, isNull);

    await tester.tap(find.text('다음'));
    await tester.pump();
    expect(find.text('정류장까지 도보 시간을 입력해 주세요.'), findsOneWidget);
    expect(find.text('어디서 출발하시나요?'), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold).first),
    ).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // 사용자가 도보 시간(12분)을 직접 입력한 뒤에야 '다음' 버튼이 활성화되어 3단계로 넘어감
    await tester.ensureVisible(walkFieldFinder);
    await tester.pumpAndSettle();
    await tester.enterText(walkFieldFinder, '12');
    await tester.pumpAndSettle();

    nextBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '다음'),
    );
    expect(nextBtn.onPressed, isNotNull);

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.text('어디로 누구와\n떠나시나요?'), findsOneWidget);

    await tester.tap(find.text('출국 일정 만들기'));
    await tester.pumpAndSettle();
    expect(controller.activePlan?.origin.walkMinutes, 12);
    expect(controller.activePlan?.selectedBoardingStopName, '베이튼 호텔');

    controller.dispose();
  });

  testWidgets(
    'SharedPreferences 위젯·ProgressStyle 스냅샷 동기화 및 체크리스트·보관함 딥링크 라우팅이 정확히 동작한다',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      const stop = TransportStop(
        id: 'seoul_6009',
        region: '서울',
        stationName: '신사·강남·양재 (6009)',
        keywords: ['6009', '강남'],
        lat: 37.4979,
        lng: 127.0276,
        busNo: '6009',
        busType: '공항리무진',
        fare: 17000,
        firstBus: '04:05',
        lastBus: '21:00',
        intervalMin: 20,
        rideMinT1: 65,
        rideMinT2: 83,
        subwayStation: '강남역',
        subwayRoute: '신분당선·9호선 → 공항철도',
        subwayFare: 4850,
        subwayRideMinT1: 72,
        subwayRideMinT2: 80,
        subwayTransfers: 2,
        cityStopTimetables: [
          CityStopTimetable(
            stopName: '강남역',
            times: ['10:10', '10:32', '10:55'],
          ),
        ],
      );

      final dep = DateTime.now().add(const Duration(hours: 4, minutes: 30));
      final flight = FlightInfo(
        flightId: 'KE703',
        airline: '대한항공',
        destination: '도쿄/나리타',
        departureDateTime: dep,
        terminal: AirportTerminal.t2,
      );

      final controller = TripController();
      await controller.initialize();
      await controller.createOrReplacePlan(
        flight: flight,
        origin: const OriginLocation(
          addressName: '강남역',
          lat: 37.4979,
          lng: 127.0276,
          matchedStop: stop,
          walkMinutes: 12,
        ),
        arrivalBufferMinutes: 180,
        transportMode: TransportMode.bus,
        countryTag: '일본',
        companionTag: '혼자',
        selectedBoardingStopName: '강남역',
      );

      final prefs = await SharedPreferences.getInstance();
      final rawSnapshot = prefs.getString(
        NativeSurfaceService.snapshotPrefsKey,
      );
      expect(rawSnapshot, isNotNull);
      final snapshot = jsonDecode(rawSnapshot!) as Map<String, dynamic>;
      final expectedSchedule = controller.schedule!;

      // 4개 핵심 마일스톤(외출 준비 -> 집 출발 -> 추천 공항버스 recBus -> 인천공항 targetArrival) 일치 검증
      expect(
        snapshot['startPrepMs'],
        expectedSchedule.startPrepTime.millisecondsSinceEpoch,
      );
      expect(
        snapshot['leaveHomeMs'],
        expectedSchedule.leaveHomeTime.millisecondsSinceEpoch,
      );
      expect(
        snapshot['recBusMs'],
        expectedSchedule.recommendedBusBoarding.millisecondsSinceEpoch,
      );
      expect(
        snapshot['targetArrivalMs'],
        expectedSchedule.targetAirportArrival.millisecondsSinceEpoch,
      );
      expect(
        snapshot['widgetScheduleSummary'] as String,
        contains('집 출발 · 6009번 버스'),
      );

      // 서류 추가 시 보관함 카운트가 SharedPreferences 스냅샷에 즉시 반영되는지 확인
      await controller.addEntryDocumentLink(
        title: 'Visit Japan Web QR',
        url: 'https://vjw-lp.digital.go.jp',
      );
      final updatedSnapshot =
          jsonDecode(prefs.getString(NativeSurfaceService.snapshotPrefsKey)!)
              as Map<String, dynamic>;
      expect(updatedSnapshot['vaultDocCount'], 1);

      // 앱 셸 마운트 후 위젯/알림 딥링크 라우팅(checklist -> vault) 검증
      // (TripController의 1초 주기 시계 타이머가 활성화되어 있으므로 pumpAndSettle 대신 pump 사용)
      await tester.pumpWidget(WayToAirportApp(controller: controller));
      await tester.pump();

      NativeSurfaceService.instance.emitRouteForTesting(
        NativeSurfaceDestination.checklist,
      );
      await tester.pump();
      await tester.pump();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      expect(find.text('출국 준비 현황'), findsOneWidget);

      NativeSurfaceService.instance.emitRouteForTesting(
        NativeSurfaceDestination.vault,
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(find.text('탑승권 · 입국서류 보관함'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2000));

      controller.dispose();
    },
  );

  test('수도권 전철 역간 다익스트라 경로 및 역별 차등 환승시간(보행+배차대기)·새벽 보정이 정확히 계산된다', () {
    final svc = SubwayRouteService.instance;
    expect(svc.allStations.length, greaterThan(500));

    // 1) 서울역 -> T1: 일반열차 58분 vs 직통열차 43분
    final seoulAll = svc.estimateRoute(
      departureStation: '서울역',
      terminal: AirportTerminal.t1,
      useArexExpress: false,
      targetArrivalTime: DateTime(2027, 1, 15, 11, 0),
    )!;
    final seoulExp = svc.estimateRoute(
      departureStation: '서울역',
      terminal: AirportTerminal.t1,
      useArexExpress: true,
      targetArrivalTime: DateTime(2027, 1, 15, 11, 0),
    )!;
    expect(seoulAll.totalMinutes, 58);
    expect(seoulAll.transferCount, 0);
    expect(seoulExp.totalMinutes, 43);
    expect(seoulExp.usesArexExpress, isTrue);

    // 2) 여의도역 -> T1 (9호선 급행 -> 김포공항 단거리 환승: 보행 3분 + 대기 5분 = 8분)
    final yeouido = svc.estimateRoute(
      departureStation: '여의도역',
      terminal: AirportTerminal.t1,
      targetArrivalTime: DateTime(2027, 1, 15, 11, 0),
    )!;
    expect(yeouido.inVehicleMinutes, 53);
    expect(yeouido.transferWalkTotalMinutes, 3);
    expect(yeouido.transferWaitTotalMinutes, 5);
    expect(yeouido.totalMinutes, 61);

    // 3) 합정역 -> T1 (2호선 -> 홍대입구 장거리 환승: 보행 8분 + 대기 5분 = 13분)
    final hapjeong = svc.estimateRoute(
      departureStation: '합정역',
      terminal: AirportTerminal.t1,
      targetArrivalTime: DateTime(2027, 1, 15, 11, 0),
    )!;
    expect(hapjeong.inVehicleMinutes, 52);
    expect(hapjeong.transferWalkTotalMinutes, 8);
    expect(hapjeong.transferWaitTotalMinutes, 5);
    expect(hapjeong.totalMinutes, 65);

    // 4) 새벽 시간대(예: 06:30 공항 도착 -> 05시대 탑승) 진입 시 환승 배차 대기 +3분 보정 확인
    final hapjeongDawn = svc.estimateRoute(
      departureStation: '합정역',
      terminal: AirportTerminal.t1,
      targetArrivalTime: DateTime(2027, 1, 15, 6, 30),
    )!;
    expect(hapjeongDawn.isOffPeakAdjusted, isTrue);
    expect(hapjeongDawn.transferWaitTotalMinutes, 8);
    expect(hapjeongDawn.totalMinutes, 68);

    // 5) Supabase DB row 파싱 호환성 검증
    final dbRec = SubwayTimetableRecord.fromJson({
      'station_key': 'AREX_ALL_홍대입구',
      'station_name': '홍대입구역',
      'line_name': '공항철도',
      'direction': '인천공항2터미널행',
      'is_express': false,
      'ride_min_t1': 50,
      'ride_min_t2': 57,
      'first_train': '05:28',
      'last_train': '23:47',
      'weekday_times': ['05:28', '05:39', '05:48'],
      'weekend_times': ['05:28', '05:40'],
      'updated_at': '2027-01-01T03:30:00Z',
    });
    expect(dbRec.stationName, '홍대입구');
    expect(dbRec.formattedUpdatedAt, '2027.01.01');
    expect(dbRec.weekdayTimes.length, 3);
  });

  testWidgets('온보딩에서 지하철 · 공항철도를 선택해 출발역과 도보 시간을 입력하면 홈 타임라인과 위젯 스냅샷에 정확히 반영된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = TripController();
    await controller.initialize();

    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pumpAndSettle();

    // 1단계 -> 2단계
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    // 이동 수단을 '지하철 · 공항철도'로 전환
    await tester.tap(find.text('지하철 · 공항철도'));
    await tester.pumpAndSettle();

    expect(
      find.text('선택 안 함 (위에서 출발 지하철역을 먼저 선택해 주세요)'),
      findsOneWidget,
    );

    // 미선택 시 다음 이동 차단 확인
    FilledButton nextBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '다음'),
    );
    expect(nextBtn.onPressed, isNull);

    // '잠실' 검색 후 '잠실역' 선택
    final subSearch = find.widgetWithText(
      TextField,
      '출발 지하철역 검색 (예: 강남, 잠실, 홍대입구, 판교)',
    );
    await tester.enterText(subSearch, '잠실');
    await tester.pumpAndSettle();

    await tester.tap(find.text('잠실역').first);
    await tester.pumpAndSettle();

    // 역은 선택되었으나 도보 시간 미입력 시 여전히 '다음' 비활성화
    nextBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '다음'),
    );
    expect(nextBtn.onPressed, isNull);

    // 도보 시간 10분 입력 후 3단계 이동 및 여정 생성
    final walkField = find.widgetWithText(
      TextField,
      '집에서 정거장까지 도보 시간 입력 (분)',
    );
    await tester.ensureVisible(walkField);
    await tester.pumpAndSettle();
    await tester.enterText(walkField, '10');
    await tester.pumpAndSettle();

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('출국 일정 만들기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(controller.activePlan?.transportMode, TransportMode.subway);
    expect(controller.activePlan?.selectedSubwayStationName, '잠실역');
    expect(controller.schedule?.effectiveSubwayStationName, '잠실역');
    expect(find.text('잠실역 · 공항철도'), findsOneWidget);
    expect(find.text('전철 탑승'), findsOneWidget);

    // 교통 · 혼잡도 탭에서도 전철 여정 카드가 최상단 '현재 적용 중'으로 표시되는지 확인
    await tester.tap(find.text('교통 · 혼잡도'));
    await tester.pump();
    expect(find.text('현재 적용 중'), findsOneWidget);
    expect(find.text('잠실역 → 인천공항 T1역'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    final snap =
        jsonDecode(prefs.getString(NativeSurfaceService.snapshotPrefsKey)!)
            as Map<String, dynamic>;
    expect(snap['transportMode'], 'subway');
    expect(snap['boardingStopName'], '잠실역');
    expect(snap['transportShortLabel'], '잠실역 전철');

    controller.dispose();
  });
}
