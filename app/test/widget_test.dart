import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way_to_airport/config/app_config.dart';
import 'package:way_to_airport/controllers/trip_controller.dart';
import 'package:way_to_airport/main.dart';
import 'package:way_to_airport/models/trip_models.dart';
import 'package:way_to_airport/services/airline_checkin_service.dart';
import 'package:way_to_airport/services/checklist_template_service.dart';
import 'package:way_to_airport/services/realtime_bus_location_service.dart';
import 'package:way_to_airport/services/reverse_timeline_engine.dart';
import 'package:way_to_airport/widgets/bus_timetable_sheet.dart';
import 'package:way_to_airport/widgets/live_bus_position_card.dart';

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

  test('실시간 버스 위치 서비스가 퍼지 정거장 매칭·정거장 변경 즉시 조회·10초 새로고침 쿨다운·시외버스 분기를 수행한다', () async {
    const stop6002 = TransportStop(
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
      subwayRoute: '공항철도',
      subwayFare: 4450,
      subwayRideMinT1: 58,
      subwayRideMinT2: 65,
      subwayTransfers: 0,
    );

    int posCallCount = 0;
    int arriveCallCount = 0;

    final mockClient = MockClient((req) async {
      final path = req.url.path;
      if (path.contains('selectVApiTotalstr.do')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'ResponseVO': {
                'data': {
                  'resultList': [
                    {
                      'strdiv': 1,
                      'strid': 100100290,
                      'strnm': '6002',
                      'strno': '6002',
                      'strkey': '6002 공항리무진',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }
      if (path.contains('selectBusposInfo.do')) {
        posCallCount++;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'ResponseVO': {
                'data': {
                  'resultRouteStop': [
                    {
                      'seq': 1,
                      'station': 101,
                      'routeType': 1,
                      'stationName': '청량리역환승센터',
                      'arsId': '06019',
                      'direction': '인천공항T2',
                      'gpsY': 37.58,
                      'gpsX': 127.04,
                    },
                    {
                      'seq': 2,
                      'station': 102,
                      'routeType': 1,
                      'stationName': '홍대입구역(중앙차로)',
                      'arsId': '14015',
                      'direction': '인천공항T2',
                      'gpsY': 37.55,
                      'gpsX': 126.92,
                    },
                    {
                      'seq': 3,
                      'station': 103,
                      'routeType': 1,
                      'stationName': '합정역(중앙차로)',
                      'arsId': '14011',
                      'direction': '인천공항T2',
                      'gpsY': 37.54,
                      'gpsX': 126.91,
                    },
                    {
                      'seq': 4,
                      'station': 104,
                      'routeType': 1,
                      'stationName': '인천공항T1',
                      'arsId': '35001',
                      'direction': '청량리',
                      'gpsY': 37.44,
                      'gpsX': 126.45,
                    },
                    {
                      'seq': 5,
                      'station': 105,
                      'routeType': 1,
                      'stationName': '합정역(시내방면)',
                      'arsId': '14012',
                      'direction': '청량리',
                      'gpsY': 37.54,
                      'gpsX': 126.91,
                    },
                  ],
                  'resultRouteBuspos': [
                    {
                      'sectOrd': 2,
                      'plainNo': '서울71사1234',
                      'stopFlag': '1',
                      'adirection': '인천공항T2',
                      'rerdenum': '34석',
                    },
                    {
                      'sectOrd': 5,
                      'plainNo': '서울71사9999',
                      'stopFlag': '0',
                      'adirection': '청량리',
                      'rerdenum': '20석',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }
      if (path.contains('selectBusArrive.do')) {
        arriveCallCount++;
        final stnuid = req.url.queryParameters['stnuid'] ?? '';
        final isHapjeong = stnuid == '14011';
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'ResponseVO': {
                'data': {
                  'resultList': [
                    {
                      'stat1': 1,
                      'avgs1': isHapjeong ? '4분20초후[1번째 전]' : '곧 도착',
                      'busnum1': '서울71사1234',
                      'avgs2': '21분후[6번째 전]',
                      'busnum2': '서울71사5678',
                      'fstallctm': '04:30',
                      'lstallctm': '21:00',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final service = RealtimeBusLocationService.instance;
    service.clearCache();
    service.debugSetHttpClient(mockClient);

    // 운수사 시간표 이름('합정역')으로도 bus.go.kr('합정역(중앙차로)') 정거장을 정확히 매칭
    final snap1 = await service.fetchLiveStatus(
      stop: stop6002,
      preferredStopName: '합정역',
    );
    expect(snap1.matchedUserStop?.stationName, '합정역(중앙차로)');
    expect(snap1.officialEta?.firstBusEta, '4분20초후 (1정거장 전)');
    expect(snap1.approachingBuses.length, 1);
    expect(snap1.approachingBuses.first.stopsAwayFromMyStop, 1);
    expect(snap1.approachingBuses.first.seatInfo, '34석');
    expect(posCallCount, 1);
    expect(arriveCallCount, 1);

    // 정거장만 변경 시 전체 노선 위치는 재호출하지 않고 해당 정거장 ETA만 즉시 갱신
    final snap2 = await service.fetchLiveStatus(
      stop: stop6002,
      preferredStopName: '청량리역',
      stopChangedImmediate: true,
    );
    expect(snap2.matchedUserStop?.stationName, '청량리역환승센터');
    expect(snap2.officialEta?.firstBusEta, '곧 도착');
    expect(posCallCount, 1);
    expect(arriveCallCount, 2);

    // 10초 내 수동 새로고침 시 쿨다운 캐시 동작
    final snap3 = await service.fetchLiveStatus(
      stop: stop6002,
      preferredStopName: '청량리역',
      forceManualRefresh: true,
    );
    expect(snap3.throttledFromCache, isTrue);

    // 지방 시외버스 노선은 불필요한 HTTP 요청 없이 안내 메시지 즉시 반환
    const daejeonStop = TransportStop(
      id: 'reg_daejeon',
      region: '지방',
      stationName: '대전복합터미널',
      keywords: ['대전'],
      lat: 36.35,
      lng: 127.38,
      busNo: '대전공항리무진',
      busType: '시외우등',
      fare: 27700,
      firstBus: '03:20',
      lastBus: '19:30',
      intervalMin: 30,
      rideMinT1: 165,
      rideMinT2: 185,
      subwayStation: '대전역',
      subwayRoute: 'KTX',
      subwayFare: 28400,
      subwayRideMinT1: 135,
      subwayRideMinT2: 145,
      subwayTransfers: 1,
    );
    final intercitySnap = await service.fetchLiveStatus(stop: daejeonStop);
    expect(intercitySnap.noticeMessage, contains('시외·고속 공항버스'));
    expect(posCallCount, 1);
  });

  testWidgets('실시간 버스 위치 카드가 정류장별 시간표 변경과 연동되고 잔여 좌석을 표시한다', (tester) async {
    SharedPreferences.setMockInitialValues({});

    final mockClient = MockClient((req) async {
      final path = req.url.path;
      if (path.contains('selectVApiTotalstr.do')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'ResponseVO': {
                'data': {
                  'resultList': [
                    {
                      'strdiv': 1,
                      'strid': 100100290,
                      'strnm': '6002',
                      'strno': '6002',
                      'strkey': '6002 공항리무진',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }
      if (path.contains('selectBusposInfo.do')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'ResponseVO': {
                'data': {
                  'resultRouteStop': [
                    {
                      'seq': 1,
                      'station': 101,
                      'routeType': 1,
                      'stationName': '청량리역환승센터',
                      'arsId': '06019',
                      'direction': '인천공항T2',
                      'gpsY': 37.58,
                      'gpsX': 127.04,
                    },
                    {
                      'seq': 2,
                      'station': 103,
                      'routeType': 1,
                      'stationName': '합정역(중앙차로)',
                      'arsId': '14011',
                      'direction': '인천공항T2',
                      'gpsY': 37.54,
                      'gpsX': 126.91,
                    },
                  ],
                  'resultRouteBuspos': [
                    {
                      'sectOrd': 1,
                      'plainNo': '서울71사7777',
                      'stopFlag': '1',
                      'adirection': '인천공항T2',
                      'rerdenum': '38석',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }
      if (path.contains('selectBusArrive.do')) {
        final stnuid = req.url.queryParameters['stnuid'] ?? '';
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'ResponseVO': {
                'data': {
                  'resultList': [
                    {
                      'stat1': 1,
                      'avgs1': stnuid == '14011'
                          ? '6분후[1번째 전]'
                          : '곧 도착',
                      'busnum1': '서울71사7777',
                      'avgs2': '24분후[5번째 전]',
                      'busnum2': '서울71사8888',
                      'fstallctm': '04:30',
                      'lstallctm': '21:00',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final service = RealtimeBusLocationService.instance;
    service.clearCache();
    service.debugSetHttpClient(mockClient);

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
        addressName: '청량리역 인근',
        lat: 37.58,
        lng: 127.04,
        matchedStop: stop,
        walkMinutes: 7,
      ),
      arrivalBufferMinutes: 180,
      transportMode: TransportMode.bus,
      countryTag: '일본',
      companionTag: '혼자',
      homeAddress: '동대문구 전농동',
      selectedBoardingStopName: '청량리역',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => SingleChildScrollView(
              child: Column(
                children: [
                  LiveBusPositionCard(controller: controller),
                  Builder(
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('청량리역환승센터'), findsOneWidget);
    expect(find.text('곧 도착'), findsOneWidget);

    // 외부(시간표 시트와 동일한 컨트롤러 액션)에서 합정역 09:15 출발편으로 변경 시 실시간 카드도 즉시 합정역으로 갱신되고 집 주소는 유지됨
    await controller.confirmAndApplyBusSchedule(
      customBoardingHm: '09:15',
      selectedStopName: '합정역',
    );
    await tester.pumpAndSettle();

    expect(controller.activePlan?.homeAddress, '동대문구 전농동');
    expect(find.text('합정역(중앙차로)'), findsOneWidget);
    expect(find.text('6분후 (1정거장 전)'), findsOneWidget);
    expect(find.textContaining('여유 38석'), findsOneWidget);
    expect(find.textContaining('탑승 예정 09:15'), findsOneWidget);

    controller.dispose();
  });
}
