import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way_to_airport/config/app_config.dart';
import 'package:way_to_airport/controllers/trip_controller.dart';
import 'package:way_to_airport/main.dart';
import 'package:way_to_airport/models/trip_models.dart';
import 'package:way_to_airport/services/checklist_template_service.dart';
import 'package:way_to_airport/services/public_api_service.dart';
import 'package:way_to_airport/services/reverse_timeline_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('ko_KR', null);
  });

  test('역산 타임라인 엔진 및 유심사 eSIM·국가별 입국규정 링크가 정상 생성된다', () {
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
      firstBus: '04:35',
      lastBus: '21:05',
      intervalMin: 20,
      rideMinT1: 55,
      rideMinT2: 73,
      subwayStation: '합정역',
      subwayRoute: '2호선 → 홍대입구 공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 1,
    );

    final checklist = ChecklistTemplateService.generate(
      country: '일본',
      companion: '가족·아이 동반',
    );

    // 유심사 제휴 링크 검증
    final roamingItem = checklist.firstWhere((e) => e.id == 'core_roaming');
    expect(roamingItem.linkUrl, AppConfig.usimsaAffiliateUrl);
    expect(roamingItem.linkUrl, 'https://usimsa.com/affiliate/5268');
    expect(roamingItem.isHighlightLink, isTrue);

    // 일본 Visit Japan Web 및 가족관계증명서 공식 링크 검증
    expect(
      checklist.any(
        (c) =>
            c.id == 'cnt_jp_vjw' &&
            (c.linkUrl?.contains('digital.go.jp') ?? false),
      ),
      isTrue,
    );
    expect(
      checklist.any(
        (c) =>
            c.id == 'cmp_fam_cert' &&
            (c.linkUrl?.contains('efamily.scourt.go.kr') ?? false),
      ),
      isTrue,
    );

    final dep = DateTime(2027, 1, 15, 13, 35);
    final plan = TripPlan(
      flight: FlightInfo(
        flightId: 'KE703',
        airline: '대한항공',
        destination: '도쿄/나리타',
        departureDateTime: dep,
        terminal: AirportTerminal.t1,
      ),
      origin: const OriginLocation(
        addressName: '합정역 인근',
        lat: 37.54946,
        lng: 126.91373,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      checklist: checklist,
      alertToggles: const {},
    );

    final schedule = ReverseTimelineEngine.calculate(plan);
    expect(schedule.recommendedBusBoarding, DateTime(2027, 1, 15, 9, 35));
    expect(schedule.leaveHomeTime, DateTime(2027, 1, 15, 9, 23));
    expect(schedule.alerts.length, 7);
  });

  test('전체 공항버스 데이터가 전 권역(서울·심야·경기·인천·지방)에 걸쳐 조회되며 항공편 더미 폴백이 없다', () async {
    final api = PublicApiService();

    final allBuses = await api.getAllAirportBuses();
    expect(allBuses.length, greaterThanOrEqualTo(60));
    expect(allBuses.any((b) => b.region == '서울' && b.busNo == '6009'), isTrue);
    expect(allBuses.any((b) => b.region == '심야' && b.busNo == 'N6000'), isTrue);
    expect(allBuses.any((b) => b.region == '경기' && b.busNo == 'A4100'), isTrue);
    expect(allBuses.any((b) => b.region == '인천' && b.busNo == '111'), isTrue);
    expect(allBuses.any((b) => b.region == '지방'), isTrue);

    final flightRes = await api.searchFlightsByCode(
      flightCode: 'KE9999',
      departureDate: DateTime(2027, 1, 15),
    );
    expect(flightRes.flights, isEmpty);
  });

  testWidgets('첫 실행 시 사용자 API 키 버튼 없이 깔끔한 온보딩 화면이 표시된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = TripController();
    await controller.initialize();

    await tester.pumpWidget(WayToAirportApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('어디서 언제 출발하시나요?'), findsOneWidget);
    expect(find.text('무료 API키 등록'), findsNothing);
    expect(find.text('인천공항 T1'), findsOneWidget);
    expect(find.text('인천공항 T2'), findsOneWidget);

    controller.dispose();
  });
}
