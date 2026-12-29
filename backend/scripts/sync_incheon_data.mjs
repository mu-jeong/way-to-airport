/**
 * 인천국제공항공사 공공데이터 Open API -> Supabase 동기화 스크립트
 * 외부 패키지 설치 없이 Node.js 20+ 내장 fetch만으로 동작합니다.
 *
 * 필수 환경변수 (GitHub Actions Secrets):
 * - DATA_GO_KR_SERVICE_KEY    : 공공데이터포털 일반 인증키
 * - SUPABASE_URL              : 예) https://xxxx.supabase.co
 * - SUPABASE_SERVICE_ROLE_KEY : Supabase service_role secret key
 * - SYNC_MODE                 : 'all' | 'flights' | 'buses' | 'congestion'
 */

const rawDataGoKey = (process.env.DATA_GO_KR_SERVICE_KEY || '').trim();
const supabaseUrl = (process.env.SUPABASE_URL || '').trim().replace(/\/$/, '');
const supabaseServiceKey = (process.env.SUPABASE_SERVICE_ROLE_KEY || '').trim();
const syncMode = (process.env.SYNC_MODE || 'all').trim().toLowerCase();

if (!rawDataGoKey || !supabaseUrl || !supabaseServiceKey) {
  console.error('필수 환경변수(DATA_GO_KR_SERVICE_KEY, SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY)가 설정되지 않았습니다.');
  process.exit(1);
}

const encodedServiceKey = rawDataGoKey.includes('%')
  ? rawDataGoKey
  : encodeURIComponent(rawDataGoKey);

function buildDataGoUrl(path, params = {}) {
  const qs = [`serviceKey=${encodedServiceKey}`];
  for (const [k, v] of Object.entries(params)) {
    qs.push(`${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`);
  }
  return `https://apis.data.go.kr${path}?${qs.join('&')}`;
}

function extractItems(json) {
  const items = json?.response?.body?.items;
  if (!items) return [];
  if (Array.isArray(items)) return items;
  if (Array.isArray(items.item)) return items.item;
  if (items.item && typeof items.item === 'object') return [items.item];
  return [];
}

function getKstNow() {
  return new Date(Date.now() + 9 * 3600 * 1000);
}

function kstDateString(offsetDays = 0) {
  const d = new Date(Date.now() + 9 * 3600 * 1000 + offsetDays * 86400 * 1000);
  const yyyy = d.getUTCFullYear();
  const mm = String(d.getUTCMonth() + 1).padStart(2, '0');
  const dd = String(d.getUTCDate()).padStart(2, '0');
  return `${yyyy}${mm}${dd}`;
}

async function supabaseUpsert(table, rows, onConflictCols) {
  if (!rows.length) return;
  const chunkSize = 500;
  for (let i = 0; i < rows.length; i += chunkSize) {
    const chunk = rows.slice(i, i + chunkSize);
    const url = `${supabaseUrl}/rest/v1/${table}?on_conflict=${encodeURIComponent(onConflictCols)}`;
    const res = await fetch(url, {
      method: 'POST',
      headers: {
        'apikey': supabaseServiceKey,
        'Authorization': `Bearer ${supabaseServiceKey}`,
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      },
      body: JSON.stringify(chunk),
    });
    if (!res.ok) {
      const errText = await res.text();
      throw new Error(`Supabase upsert 실패 (${table}): ${res.status} ${errText}`);
    }
  }
}

async function supabaseDeleteByFilter(table, queryFilter) {
  const url = `${supabaseUrl}/rest/v1/${table}?${queryFilter}`;
  await fetch(url, {
    method: 'DELETE',
    headers: {
      'apikey': supabaseServiceKey,
      'Authorization': `Bearer ${supabaseServiceKey}`,
    },
  });
}

async function syncFlights() {
  console.log('[1] 인천공항 여객 출발 항공편 동기화 시작...');
  const todayYmd = kstDateString(0);
  const rowMap = new Map();

  // A. 주간 운항 현황 (D+0 ~ D+6) 수집
  for (let page = 1; page <= 8; page++) {
    const url = buildDataGoUrl(
      '/B551177/StatusOfPassengerFlightsDSOdp/getPassengerDeparturesDSOdp',
      { lang: 'K', numOfRows: 1000, pageNo: page, type: 'json' }
    );
    const res = await fetch(url);
    if (!res.ok) break;
    const data = await res.json();
    const items = extractItems(data);
    if (!items.length) break;

    for (const item of items) {
      const parsed = parseFlightItem(item, todayYmd);
      if (parsed) {
        const key = `${parsed.flight_id}|${parsed.schedule_date}|${parsed.dep_time}`;
        rowMap.set(key, parsed);
      }
    }
    if (items.length < 1000) break;
  }

  // B. 당일 실시간 운항현황으로 최신 카운터/탑승구/운항상태 덮어쓰기
  const liveUrl = buildDataGoUrl(
    '/B551177/StatusOfPassengerFlightsOdp/getPassengerDeparturesOdp',
    { from_time: '0000', to_time: '2400', lang: 'K', numOfRows: 2000, pageNo: 1, type: 'json' }
  );
  const liveRes = await fetch(liveUrl);
  if (liveRes.ok) {
    const liveData = await liveRes.json();
    for (const item of extractItems(liveData)) {
      const parsed = parseFlightItem(item, todayYmd);
      if (parsed) {
        const key = `${parsed.flight_id}|${parsed.schedule_date}|${parsed.dep_time}`;
        rowMap.set(key, parsed);
      }
    }
  }

  const rows = Array.from(rowMap.values());
  await supabaseUpsert('flight_departures', rows, 'flight_id,schedule_date,dep_time');
  await supabaseDeleteByFilter('flight_departures', `schedule_date=lt.${kstDateString(-1)}`);
  console.log(` -> 여객 출발편 ${rows.length}건 Upsert 완료!`);
}

function parseFlightItem(item, fallbackYmd) {
  const flightId = String(item.flightId || item.flight_id || '').trim().toUpperCase();
  const rawSched = String(item.scheduleDateTime || item.estimatedDateTime || '').replace(/[^0-9]/g, '');
  if (!flightId || rawSched.length < 4) return null;

  const scheduleDate = rawSched.length >= 12 ? rawSched.slice(0, 8) : fallbackYmd;
  const hh = rawSched.slice(-4, -2);
  const mm = rawSched.slice(-2);
  const termId = String(item.terminalid || item.terminalId || 'P01');
  const terminal = (termId === 'P03' || termId.includes('2')) ? 'T2' : 'T1';
  const airport = String(item.airport || '국제선').trim();
  const code = String(item.airportCode || '').trim();
  const destination = code && !airport.includes(code) ? `${airport} (${code})` : airport;

  return {
    flight_id: flightId,
    schedule_date: scheduleDate,
    dep_time: `${hh}:${mm}`,
    airline: String(item.airline || '항공사').trim(),
    destination,
    terminal,
    checkin_counter: String(item.chkinrange || '미배정').trim(),
    gate: String(item.gatenumber || '-').trim(),
    remark: String(item.remark || '예정').trim(),
    updated_at: new Date().toISOString(),
  };
}

async function syncBuses() {
  console.log('[2] 인천공항 전체 공항버스 정보 동기화 시작...');
  const url = buildDataGoUrl('/B551177/BusInformation/getBusInfo', {
    numOfRows: 500,
    pageNo: 1,
    type: 'json',
  });
  const res = await fetch(url);
  if (!res.ok) {
    console.warn('버스 API 응답 실패:', res.status);
    return;
  }
  const data = await res.json();
  const items = extractItems(data);
  const rowMap = new Map();

  // area 코드: 1=서울, 2=경기, 3=인천, 4=강원, 5=충청, 6=경상, 7=전라
  const areaMap = { '1': '서울', '2': '경기', '3': '인천' };

  for (const item of items) {
    const busNo = String(item.busnumber || item.busNo || '').trim();
    if (!busNo) continue;

    const isNight = /^N\d+/i.test(busNo) || busNo.includes('심야');
    const region = isNight ? '심야' : (areaMap[String(item.area || '')] || '지방');
    const routeInfo = String(item.routeinfo || '').trim();

    // 다중 요금 문자열("29000, 29000" 등)에서 첫 번째 정상 요금 숫자(3~6자리)만 안전 추출
    const fareMatch = String(item.adultfare || '').replace(/,/g, ' ').match(/\d{3,6}/);
    let fare = fareMatch ? parseInt(fareMatch[0], 10) : 17000;
    if (fare < 1000 || fare > 100000) fare = 17000;

    const cleanHm = (v, fb) => {
      const m = String(v || '').match(/(\d{2}):?(\d{2})/);
      return m ? `${m[1]}:${m[2]}` : fb;
    };

    const firstBus = cleanHm(item.toawfirst || item.t1endfirst, isNight ? '00:10' : '04:30');
    const lastBus = cleanHm(item.toawlast || item.t1endlast, isNight ? '03:50' : '20:30');

    // 평일 시간표 배열로부터 평균 배차간격 추정
    const times = String(item.t1wdayt || '').match(/\d{4}/g) || [];
    let intervalMin = 35;
    if (times.length >= 3) {
      const toM = (s) => parseInt(s.slice(0, 2), 10) * 60 + parseInt(s.slice(2, 4), 10);
      const span = Math.abs(toM(times[times.length - 1]) - toM(times[0]));
      if (span > 0) {
        intervalMin = Math.max(12, Math.min(120, Math.round(span / (times.length - 1))));
      }
    }

    // 인천공항T1/T2 제외 주요 기점·경유지 요약 생성
    const stopsList = routeInfo
      .split(',')
      .map((s) => s.trim())
      .filter((s) => s && !s.startsWith('인천공항'));
    const summaryStops = stopsList.slice(0, 5).join(' · ');
    const stationName = summaryStops ? `${summaryStops} (${busNo})` : `${region} 공항버스 (${busNo})`;

    rowMap.set(busNo.toUpperCase(), {
      bus_no: busNo,
      region,
      station_name: stationName,
      bus_type: String(item.busclass || '공항버스').trim(),
      fare,
      first_bus: firstBus,
      last_bus: lastBus,
      interval_min: intervalMin,
      route_info: routeInfo,
      updated_at: new Date().toISOString(),
    });
  }

  const rows = Array.from(rowMap.values());
  await supabaseUpsert('airport_buses', rows, 'bus_no');
  console.log(` -> 전국 인천공항버스 ${rows.length}개 전 노선 Upsert 완료!`);
}

function isWithinOperatingHours(opTimeStr, currentMinutes) {
  const trimmed = String(opTimeStr || '').trim();
  if (!trimmed) return false;
  const m = trimmed.match(/(\d{2}):(\d{2})\s*~\s*(\d{2}):(\d{2})/);
  if (!m) return true;
  const start = parseInt(m[1], 10) * 60 + parseInt(m[2], 10);
  const end = parseInt(m[3], 10) * 60 + parseInt(m[4], 10);
  if (start === 0 && end >= 1440) return true;
  if (start <= end) {
    return currentMinutes >= start && currentMinutes <= end;
  }
  return currentMinutes >= start || currentMinutes <= end;
}

function formatGateKoreanName(gateId) {
  const m = String(gateId || '').match(/DG(\d)_([EW])/i);
  if (!m) return String(gateId || '출국장');
  const side = m[2].toUpperCase() === 'E' ? '동측' : '서측';
  return `${m[1]}번 출국장 (${side})`;
}

async function syncCongestion() {
  console.log('[3] 인천공항 출국장 실시간 혼잡도 동기화 시작...');
  const url = buildDataGoUrl(
    '/B551177/statusOfDepartureCongestion/getDepartureCongestion',
    { numOfRows: 50, pageNo: 1, type: 'json' }
  );
  const res = await fetch(url);
  if (!res.ok) {
    console.warn('혼잡도 API 응답 실패:', res.status);
    return;
  }

  const data = await res.json();
  const items = extractItems(data);
  const kst = getKstNow();
  const curMin = kst.getUTCHours() * 60 + kst.getUTCMinutes();

  const rows = [];
  for (const item of items) {
    if (!isWithinOperatingHours(item.operatingTime, curMin)) continue;
    const termId = String(item.terminalId || 'P01');
    const terminal = (termId === 'P03' || termId.includes('2')) ? 'T2' : 'T1';
    const gateName = formatGateKoreanName(item.gateId);
    const waitCount = parseInt(String(item.waitLength ?? item.waitperson ?? '0'), 10) || 0;

    rows.push({
      gate_key: `${terminal}_${gateName}`,
      terminal,
      gate_name: gateName,
      wait_count: waitCount,
      updated_at: new Date().toISOString(),
    });
  }

  if (rows.length > 0) {
    await supabaseDeleteByFilter('gate_congestions', 'terminal=eq.T1');
    await supabaseUpsert('gate_congestions', rows, 'gate_key');
  }
  console.log(` -> 현재 운영 중인 출국장 ${rows.length}개 실시간 대기현황 Upsert 완료!`);
}

async function main() {
  if (syncMode === 'all' || syncMode === 'congestion') {
    await syncCongestion();
  }
  if (syncMode === 'all' || syncMode === 'buses') {
    await syncBuses();
  }
  if (syncMode === 'all' || syncMode === 'flights') {
    await syncFlights();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
