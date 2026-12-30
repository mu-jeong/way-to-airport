import '../config/app_config.dart';
import '../models/trip_models.dart';
import 'airline_checkin_service.dart';

/// 대한민국 여권 소지자(한국 출국자) 전용 맞춤 체크리스트 템플릿
class ChecklistTemplateService {
  static const List<String> countryOptions = [
    '일본',
    '동남아',
    '미주',
    '유럽',
    '중화권',
    '기타',
  ];

  static const List<String> companionOptions = [
    '혼자',
    '가족·아이 동반',
    '친구·연인',
    '출장',
  ];

  static List<ChecklistItem> generate({
    required String country,
    required String companion,
    FlightInfo? flight,
  }) {
    final airlineCheckin = flight != null
        ? AirlineCheckinService.resolve(flight)
        : null;
    final checkinHours = flight != null
        ? AirlineCheckinService.resolveOpenHoursBefore(
            flight,
            countryTag: country,
          )
        : 24;

    final items = <ChecklistItem>[
      const ChecklistItem(
        id: 'core_passport_real',
        title: '대한민국 여권 실물을 가방에 넣었는지 현관에서 최종 확인',
        stage: ChecklistStage.departureDay,
        tag: '필수 확인',
        isUrgent: true,
      ),
      const ChecklistItem(
        id: 'core_roaming',
        title: '해외 eSIM · 유심 구매 또는 통신사 로밍 준비',
        stage: ChecklistStage.preTrip,
        tag: '로밍 · eSIM',
        linkLabel: '유심사 eSIM · 유심 간편 구매',
        linkUrl: AppConfig.usimsaAffiliateUrl,
        isHighlightLink: true,
      ),
      const ChecklistItem(
        id: 'core_passport_exp',
        title: '여권 유효기간 6개월 이상 남았는지 확인',
        stage: ChecklistStage.preTrip,
        tag: '여권 · 서류',
        linkLabel: '외교부 여권 · 긴급여권 안내',
        linkUrl: 'https://www.passport.go.kr',
      ),
      ChecklistItem(
        id: 'core_checkin',
        title: airlineCheckin != null
            ? '${airlineCheckin.airlineName} 온라인 체크인 및 좌석 지정 (출발 $checkinHours시간 전 오픈)'
            : '항공사 온라인 체크인 및 좌석 지정 (보통 출발 24시간 전, 대한항공·아시아나 비미주 48시간 전)',
        stage: ChecklistStage.preTrip,
        tag: '출발 $checkinHours시간 전',
        linkLabel: airlineCheckin != null
            ? '${airlineCheckin.airlineName} 온라인 체크인 바로가기'
            : null,
        linkUrl: airlineCheckin?.checkinUrl,
      ),
      const ChecklistItem(
        id: 'core_exchange',
        title: '환전 신청 또는 트래블카드 충전 & 신용카드 해외원화결제(DCC) 차단 설정',
        stage: ChecklistStage.preTrip,
        tag: '환전·결제',
      ),
      const ChecklistItem(
        id: 'core_battery',
        title: '보조배터리·전자담배 위탁 금지 → 기내 직접 소지 (단자 절연·지퍼백 보관 규정 준수)',
        stage: ChecklistStage.departureDay,
        tag: '수하물 규정',
        isUrgent: true,
        linkLabel: '기내 반입 규정 검색 (항공보안365)',
        linkUrl: 'https://www.avsec365.or.kr',
      ),
      const ChecklistItem(
        id: 'core_liquid',
        title: '기내 반입 액체·젤류(화장품·치약·김치 등) 100ml 이하 용기·1L 지퍼백 분리',
        stage: ChecklistStage.departureDay,
        tag: '수하물 규정',
        linkLabel: '액체·음식물 보안검색 기준 보기',
        linkUrl: 'https://www.avsec365.or.kr',
      ),
      const ChecklistItem(
        id: 'core_house',
        title: '집 창문 잠금, 가스밸브·멀티탭 전원 차단, 음식물 쓰레기 정리',
        stage: ChecklistStage.departureDay,
        tag: '집 단속',
      ),
    ];

    // 대한민국 여권 소지자 기준 국가별 입국신고서·무비자 규정 및 준비물
    switch (country) {
      case '일본':
        items.addAll(const [
          ChecklistItem(
            id: 'cnt_jp_vjw',
            title: 'Visit Japan Web 한국어 입국·세관신고 작성 및 QR 캡처 (한국여권 90일 무비자)',
            stage: ChecklistStage.preTrip,
            tag: '🇯🇵 일본 입국신고',
            isCustom: true,
            linkLabel: 'Visit Japan Web(한국어) 작성',
            linkUrl: 'https://vjw-lp.digital.go.jp/ko/',
          ),
          ChecklistItem(
            id: 'cnt_jp_rule',
            title: '일본 반입금지 품목(육포·소시지 등 육가공품, 고가 금제품 세관신고) 확인',
            stage: ChecklistStage.preTrip,
            tag: '🇯🇵 일본 세관규정',
            isCustom: true,
            linkLabel: '외교부 해외안전여행 일본 공지',
            linkUrl: 'https://www.0404.go.kr',
          ),
          ChecklistItem(
            id: 'cnt_jp_plug',
            title: '110V 돼지코 어댑터 & 동전지갑·소액 엔화 현금 챙기기',
            stage: ChecklistStage.departureDay,
            tag: '🇯🇵 일본 맞춤',
            isCustom: true,
          ),
        ]);
        break;
      case '미주':
        items.addAll(const [
          ChecklistItem(
            id: 'cnt_us_esta',
            title: '미국 ESTA 전자여행허가 신청·승인 확인 (한국인 무비자 입국 시 최소 72시간 전 필수)',
            stage: ChecklistStage.preTrip,
            tag: '🇺🇸 미국 ESTA 필수',
            isCustom: true,
            linkLabel: '미국 ESTA 공식 사이트(한국어 지원)',
            linkUrl: 'https://esta.cbp.dhs.gov/',
          ),
          ChecklistItem(
            id: 'cnt_us_rule',
            title: '캐나다 방문 시 eTA 신청 및 미주 세관 반입금지 식품(라면 스프·농축산물 등) 확인',
            stage: ChecklistStage.preTrip,
            tag: '🇺🇸 미주 입국규정',
            isCustom: true,
            linkLabel: '외교부 미주 국가별 입국규정',
            linkUrl: 'https://www.0404.go.kr',
          ),
          ChecklistItem(
            id: 'cnt_us_tsa',
            title: '위탁 캐리어 TSA 규격 자물쇠 사용 및 체류 숙소 영문 주소·연락처 메모',
            stage: ChecklistStage.departureDay,
            tag: '🇺🇸 미주 맞춤',
            isCustom: true,
          ),
        ]);
        break;
      case '동남아':
        items.addAll(const [
          ChecklistItem(
            id: 'cnt_sea_entry',
            title: '방문국 온라인 입국카드 필수 여부 확인 (싱가포르 SGAC·말레이시아 MDAC·태국 등)',
            stage: ChecklistStage.preTrip,
            tag: '🇻🇳 동남아 입국신고',
            isCustom: true,
            linkLabel: '외교부 동남아 국가별 입국규정',
            linkUrl: 'https://www.0404.go.kr',
          ),
          ChecklistItem(
            id: 'cnt_sea_etravel',
            title: '(필리핀 출국 시 필수) 출발 72시간 이내 필리핀 eTravel 무료 등록 및 QR 저장',
            stage: ChecklistStage.preTrip,
            tag: '🇵🇭 필리핀 eTravel',
            isCustom: true,
            linkLabel: '필리핀 eTravel 공식 등록',
            linkUrl: 'https://etravel.gov.ph/',
          ),
          ChecklistItem(
            id: 'cnt_sea_grab',
            title: '그랩(Grab) 앱 설치 및 한국에서 미리 본인인증·해외결제 카드 등록',
            stage: ChecklistStage.preTrip,
            tag: '🇻🇳 동남아 맞춤',
            isCustom: true,
            linkLabel: 'Grab 한국어 안내 보기',
            linkUrl: 'https://www.grab.com/kr/',
          ),
          ChecklistItem(
            id: 'cnt_sea_med',
            title: '비상 상비약(배탈·지사제·해열진통제·밴드) 및 모기기피제 챙기기',
            stage: ChecklistStage.departureDay,
            tag: '🇻🇳 동남아 맞춤',
            isCustom: true,
          ),
        ]);
        break;
      case '유럽':
        items.addAll(const [
          ChecklistItem(
            id: 'cnt_eu_eta',
            title: '영국 입국·경유 시 영국 ETA 사전 승인 필수 / 쉥겐 국가(한국여권 90일 무비자) 규정 확인',
            stage: ChecklistStage.preTrip,
            tag: '🇪🇺 유럽·영국 입국허가',
            isCustom: true,
            linkLabel: '영국 ETA 공식 신청 사이트',
            linkUrl:
                'https://www.gov.uk/guidance/apply-for-an-electronic-travel-authorisation-eta',
          ),
          ChecklistItem(
            id: 'cnt_eu_ins',
            title: '해외여행자 보험 가입(영문 증서 저장) 및 소매치기 방지 스트랩 준비',
            stage: ChecklistStage.preTrip,
            tag: '🇪🇺 유럽 안전준비',
            isCustom: true,
            linkLabel: '외교부 유럽 국가별 안전·입국정보',
            linkUrl: 'https://www.0404.go.kr',
          ),
          ChecklistItem(
            id: 'cnt_eu_plug',
            title: '유럽형 멀티어댑터(유럽 일부 C/F·영국 G타입) 및 기내용 목베개·슬리퍼 챙기기',
            stage: ChecklistStage.departureDay,
            tag: '🇪🇺 유럽 맞춤',
            isCustom: true,
          ),
        ]);
        break;
      case '중화권':
        items.addAll(const [
          ChecklistItem(
            id: 'cnt_cn_twac',
            title: '(대만 출국 시) 대만 온라인 입국신고서(TWAC) 사전 작성 (한국여권 90일 무비자)',
            stage: ChecklistStage.preTrip,
            tag: '🇹🇼 대만 입국신고',
            isCustom: true,
            linkLabel: '대만 온라인 입국신고서(TWAC)',
            linkUrl: 'https://twac.immigration.gov.tw/',
          ),
          ChecklistItem(
            id: 'cnt_cn_pay',
            title: '알리페이·위챗페이 한국 카드 사전 연동 및 중국 무비자·비자 최신 입국규정 확인',
            stage: ChecklistStage.preTrip,
            tag: '🇨🇳 중화권 결제·규정',
            isCustom: true,
            linkLabel: '외교부 중국·홍콩·마카오 입국규정',
            linkUrl: 'https://www.0404.go.kr',
          ),
        ]);
        break;
      default:
        items.add(
          const ChecklistItem(
            id: 'cnt_etc_multi',
            title: '대한민국 여권 기준 방문국 무비자/전자비자 의무 여부 및 현지 전압 확인',
            stage: ChecklistStage.preTrip,
            tag: '🌍 해외 입국규정',
            isCustom: true,
            linkLabel: '외교부 해외안전여행 국가별 규정',
            linkUrl: 'https://www.0404.go.kr',
          ),
        );
    }

    // 동행 유형별 맞춤 항목
    switch (companion) {
      case '가족·아이 동반':
        items.addAll(const [
          ChecklistItem(
            id: 'cmp_fam_cert',
            title: '영문 가족관계증명서 인터넷 무료 발급 (부모 1인·미성년 자녀 동반 출입국 대비)',
            stage: ChecklistStage.preTrip,
            tag: '👨‍👩‍👧 가족동반 서류',
            isCustom: true,
            linkLabel: '대법원 영문 증명서 무료 발급',
            linkUrl: 'https://efamily.scourt.go.kr',
          ),
          ChecklistItem(
            id: 'cmp_fam_stroller',
            title: '어린이 해열제·간식 챙기기 & 공항 체크인 시 유모차 도어투도어 태그 신청',
            stage: ChecklistStage.atAirport,
            tag: '👨‍👩‍👧 가족동반 맞춤',
            isCustom: true,
          ),
        ]);
        break;
      case '출장':
        items.addAll(const [
          ChecklistItem(
            id: 'cmp_biz_gear',
            title: '영문 명함, 노트북 충전기, 법인카드 해외결제 승인 한도·일정 등록 확인',
            stage: ChecklistStage.departureDay,
            tag: '💼 출장 맞춤',
            isCustom: true,
          ),
        ]);
        break;
      default:
        items.add(
          ChecklistItem(
            id: 'cmp_gen_doc',
            title: '숙소 예약 바우처·귀국 항공권 E-티켓 오프라인 저장 및 여권 사본 촬영',
            stage: ChecklistStage.preTrip,
            tag: '✨ $companion 맞춤',
            isCustom: true,
          ),
        );
    }

    // 인천공항 도착 후 한국인 출국자 맞춤 미션
    items.addAll(const [
      ChecklistItem(
        id: 'air_smartpass',
        title: '인천공항 스마트패스(안면인식 전용출구) 사전 등록 확인으로 출국장 대기 단축',
        stage: ChecklistStage.preTrip,
        tag: '인천공항 꿀팁',
        linkLabel: '인천공항 스마트패스 안내',
        linkUrl: 'https://www.airport.kr/ap_ko/974/subview.do',
      ),
      ChecklistItem(
        id: 'air_exchange_roam',
        title: '공항 환전소 외화 수령 및 유심사 eSIM QR 등록·로밍 활성화 최종 점검',
        stage: ChecklistStage.atAirport,
        tag: '공항 도착 후',
        linkLabel: 'eSIM 미구매 시 유심사 즉시 발급',
        linkUrl: AppConfig.usimsaAffiliateUrl,
        isHighlightLink: true,
      ),
      ChecklistItem(
        id: 'air_baggage_wait',
        title: '위탁수하물 부친 뒤 5분간 보안 검사 대기 후 가장 한산한 출국장 입장',
        stage: ChecklistStage.atAirport,
        tag: '공항 도착 후',
      ),
    ]);

    return items;
  }

  static List<ChecklistItem> hydrateLinks({
    required List<ChecklistItem> existing,
    required String country,
    required String companion,
    FlightInfo? flight,
  }) {
    final latestTemplates = generate(
      country: country,
      companion: companion,
      flight: flight,
    );
    final templateById = {for (final t in latestTemplates) t.id: t};

    return existing.map((item) {
      final tpl = templateById[item.id];
      if (tpl != null) {
        return ChecklistItem(
          id: item.id,
          title: tpl.title,
          stage: tpl.stage,
          tag: tpl.tag,
          isUrgent: tpl.isUrgent,
          isCustom: tpl.isCustom,
          isDone: item.isDone,
          linkLabel: tpl.linkLabel,
          linkUrl: tpl.linkUrl,
          isHighlightLink: tpl.isHighlightLink,
        );
      }
      return item;
    }).toList();
  }

  /// 여정 변경(노선·시각·국가·동행 수정) 시 기존 완료(체크) 상태와 사용자가 직접 추가한 항목(user_*)을 보존하며 병합
  static List<ChecklistItem> mergeForUpdatedPlan({
    required List<ChecklistItem> existing,
    required String country,
    required String companion,
    FlightInfo? flight,
  }) {
    final doneById = <String, bool>{
      for (final item in existing) item.id: item.isDone,
    };
    final userCustomItems = existing
        .where((item) => item.id.startsWith('user_'))
        .toList();

    final freshTemplates = generate(
      country: country,
      companion: companion,
      flight: flight,
    ).map((tpl) {
      final prevDone = doneById[tpl.id];
      return prevDone != null ? tpl.copyWith(isDone: prevDone) : tpl;
    }).toList();

    return [...userCustomItems, ...freshTemplates];
  }
}
