import '../models/trip_models.dart';

class AirlineCheckinInfo {
  final String airlineName;
  final String checkinUrl;
  final int defaultOpenHoursBefore;

  const AirlineCheckinInfo({
    required this.airlineName,
    required this.checkinUrl,
    this.defaultOpenHoursBefore = 24,
  });
}

/// 편명(IATA 2자리 코드) 또는 항공사 한글명으로 공식 온라인 체크인 URL과 오픈 시각(48시간 전 / 24시간 전)을 매칭합니다.
class AirlineCheckinService {
  static const Map<String, AirlineCheckinInfo> _byPrefix = {
    // 국내 FSC (국제선 48시간 전 오픈, 단 미주 노선은 24시간 전)
    'KE': AirlineCheckinInfo(
      airlineName: '대한항공',
      checkinUrl:
          'https://www.koreanair.com/contents/plan-your-travel/check-in/self-check-in/online-check-in',
      defaultOpenHoursBefore: 48,
    ),
    'OZ': AirlineCheckinInfo(
      airlineName: '아시아나항공',
      checkinUrl: 'https://flyasiana.com/C/KR/KO/contents/online-check-in',
      defaultOpenHoursBefore: 48,
    ),

    // 국내 LCC 및 하이브리드 (국제선 24시간 전 오픈)
    '7C': AirlineCheckinInfo(
      airlineName: '제주항공',
      checkinUrl: 'https://www.jejuair.net/ko/main/base/index.do',
      defaultOpenHoursBefore: 24,
    ),
    'LJ': AirlineCheckinInfo(
      airlineName: '진에어',
      checkinUrl: 'https://www.jinair.com',
      defaultOpenHoursBefore: 24,
    ),
    'TW': AirlineCheckinInfo(
      airlineName: '티웨이항공',
      checkinUrl: 'https://www.twayair.com',
      defaultOpenHoursBefore: 24,
    ),
    'ZE': AirlineCheckinInfo(
      airlineName: '이스타항공',
      checkinUrl: 'https://www.eastarjet.com',
      defaultOpenHoursBefore: 24,
    ),
    'BX': AirlineCheckinInfo(
      airlineName: '에어부산',
      checkinUrl: 'https://www.airbusan.com',
      defaultOpenHoursBefore: 24,
    ),
    'RS': AirlineCheckinInfo(
      airlineName: '에어서울',
      checkinUrl: 'https://flyairseoul.com',
      defaultOpenHoursBefore: 24,
    ),
    'YP': AirlineCheckinInfo(
      airlineName: '에어프레미아',
      checkinUrl: 'https://www.airpremia.com',
      defaultOpenHoursBefore: 24,
    ),
    'RF': AirlineCheckinInfo(
      airlineName: '에어로케이',
      checkinUrl: 'https://www.aerok.com',
      defaultOpenHoursBefore: 24,
    ),

    // 주요 외항사
    'JL': AirlineCheckinInfo(
      airlineName: '일본항공(JAL)',
      checkinUrl: 'https://www.jal.co.jp/kr/ko/',
      defaultOpenHoursBefore: 24,
    ),
    'NH': AirlineCheckinInfo(
      airlineName: '전일본공수(ANA)',
      checkinUrl: 'https://www.ana.co.jp/ko/kr/',
      defaultOpenHoursBefore: 24,
    ),
    'MM': AirlineCheckinInfo(
      airlineName: '피치항공',
      checkinUrl: 'https://www.flypeach.com/ko',
      defaultOpenHoursBefore: 24,
    ),
    'VN': AirlineCheckinInfo(
      airlineName: '베트남항공',
      checkinUrl: 'https://www.vietnamairlines.com/kr/ko/home',
      defaultOpenHoursBefore: 24,
    ),
    'VJ': AirlineCheckinInfo(
      airlineName: '비엣젯항공',
      checkinUrl: 'https://www.vietjetair.com/ko',
      defaultOpenHoursBefore: 24,
    ),
    'SQ': AirlineCheckinInfo(
      airlineName: '싱가포르항공',
      checkinUrl: 'https://www.singaporeair.com/ko_KR/kr/home',
      defaultOpenHoursBefore: 48,
    ),
    'TR': AirlineCheckinInfo(
      airlineName: '스쿠트항공',
      checkinUrl: 'https://www.flyscoot.com/ko',
      defaultOpenHoursBefore: 48,
    ),
    'CX': AirlineCheckinInfo(
      airlineName: '캐세이퍼시픽',
      checkinUrl: 'https://www.cathaypacific.com/cx/ko_KR.html',
      defaultOpenHoursBefore: 48,
    ),
    'UO': AirlineCheckinInfo(
      airlineName: '홍콩익스프레스',
      checkinUrl: 'https://www.hkexpress.com/ko',
      defaultOpenHoursBefore: 48,
    ),
    'CI': AirlineCheckinInfo(
      airlineName: '중화항공',
      checkinUrl: 'https://www.china-airlines.com/kr/ko',
      defaultOpenHoursBefore: 48,
    ),
    'BR': AirlineCheckinInfo(
      airlineName: '에바항공',
      checkinUrl: 'https://www.evaair.com/ko-kr/index.html',
      defaultOpenHoursBefore: 48,
    ),
    'TG': AirlineCheckinInfo(
      airlineName: '타이항공',
      checkinUrl: 'https://www.thaiairways.com/ko-kr/',
      defaultOpenHoursBefore: 24,
    ),
    'PR': AirlineCheckinInfo(
      airlineName: '필리핀항공',
      checkinUrl: 'https://www.philippineairlines.com/kr/ko',
      defaultOpenHoursBefore: 24,
    ),
    '5J': AirlineCheckinInfo(
      airlineName: '세부퍼시픽',
      checkinUrl: 'https://www.cebupacificair.com/ko-KR',
      defaultOpenHoursBefore: 48,
    ),
    'DL': AirlineCheckinInfo(
      airlineName: '델타항공',
      checkinUrl: 'https://ko.delta.com',
      defaultOpenHoursBefore: 24,
    ),
    'UA': AirlineCheckinInfo(
      airlineName: '유나이티드항공',
      checkinUrl: 'https://www.united.com/ko/kr',
      defaultOpenHoursBefore: 24,
    ),
    'AA': AirlineCheckinInfo(
      airlineName: '아메리칸항공',
      checkinUrl: 'https://www.americanairlines.kr',
      defaultOpenHoursBefore: 24,
    ),
    'AC': AirlineCheckinInfo(
      airlineName: '에어캐나다',
      checkinUrl: 'https://www.aircanada.com/kr/ko/aco/home.html',
      defaultOpenHoursBefore: 24,
    ),
    'LH': AirlineCheckinInfo(
      airlineName: '루프트한자',
      checkinUrl: 'https://www.lufthansa.com/kr/ko/homepage',
      defaultOpenHoursBefore: 30,
    ),
    'AF': AirlineCheckinInfo(
      airlineName: '에어프랑스',
      checkinUrl: 'https://wwws.airfrance.co.kr',
      defaultOpenHoursBefore: 30,
    ),
    'KL': AirlineCheckinInfo(
      airlineName: 'KLM 네덜란드항공',
      checkinUrl: 'https://www.klm.co.kr',
      defaultOpenHoursBefore: 30,
    ),
    'AY': AirlineCheckinInfo(
      airlineName: '핀에어',
      checkinUrl: 'https://www.finnair.com/kr-ko',
      defaultOpenHoursBefore: 36,
    ),
    'TK': AirlineCheckinInfo(
      airlineName: '터키항공',
      checkinUrl: 'https://www.turkishairlines.com/ko-int/',
      defaultOpenHoursBefore: 24,
    ),
    'QR': AirlineCheckinInfo(
      airlineName: '카타르항공',
      checkinUrl: 'https://www.qatarairways.com/ko-kr/homepage.html',
      defaultOpenHoursBefore: 48,
    ),
    'EK': AirlineCheckinInfo(
      airlineName: '에미레이트항공',
      checkinUrl: 'https://www.emirates.com/kr/korean/',
      defaultOpenHoursBefore: 48,
    ),
  };

  static const List<String> _americasKeywords = [
    '로스앤젤레스',
    '뉴욕',
    '샌프란시스코',
    '시애틀',
    '애틀랜타',
    '시카고',
    '댈러스',
    '달라스',
    '워싱턴',
    '보스턴',
    '라스베이거스',
    '호놀룰루',
    '하와이',
    '괌',
    '사이판',
    '밴쿠버',
    '토론토',
    '미주',
    '미국',
    '캐나다',
    'LAX',
    'JFK',
    'EWR',
    'SFO',
    'SEA',
    'ATL',
    'ORD',
    'DFW',
    'IAD',
    'BOS',
    'LAS',
    'HNL',
    'GUM',
    'SPN',
    'YVR',
    'YYZ',
  ];

  static AirlineCheckinInfo? resolve(FlightInfo flight) {
    final code = flight.flightId.trim().toUpperCase();
    if (code.length >= 2 && code != '직접입력') {
      final prefix2 = code.substring(0, 2);
      if (_byPrefix.containsKey(prefix2)) {
        return _byPrefix[prefix2];
      }
    }

    final airline = flight.airline.trim();
    for (final entry in _byPrefix.values) {
      if (airline.contains(entry.airlineName) ||
          entry.airlineName.contains(airline)) {
        if (airline.length >= 2 && airline != '항공사' && airline != '국제선 항공편') {
          return entry;
        }
      }
    }
    return null;
  }

  /// 미주(미국·캐나다·괌·사이판) 노선 여부 판별 (현지 보안 규정상 FSC도 24시간 전 오픈)
  static bool isAmericasRoute(FlightInfo flight, String countryTag) {
    if (countryTag == '미주') return true;
    final dest = flight.destination.toUpperCase();
    return _americasKeywords.any((kw) => dest.contains(kw.toUpperCase()));
  }

  /// 해당 항공편의 실제 온라인 체크인 오픈 시간(출발 몇 시간 전인지: 48 / 36 / 30 / 24)을 반환합니다.
  static int resolveOpenHoursBefore(
    FlightInfo flight, {
    String countryTag = '',
  }) {
    if (isAmericasRoute(flight, countryTag)) {
      return 24;
    }
    final info = resolve(flight);
    return info?.defaultOpenHoursBefore ?? 24;
  }

  static String? guessAirlineNameFromCode(String rawFlightCode) {
    final code = rawFlightCode.trim().toUpperCase();
    if (code.length < 2) return null;
    return _byPrefix[code.substring(0, 2)]?.airlineName;
  }
}
