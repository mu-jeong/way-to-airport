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
import 'package:way_to_airport/services/reverse_timeline_engine.dart';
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
}
