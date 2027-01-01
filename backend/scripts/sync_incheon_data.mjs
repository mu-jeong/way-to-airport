/**
 * 인천국제공항공사 공공데이터 Open API + 운수사 공식 홈페이지 정류장별 시간표 + 수도권 전철·공항철도 시간표 -> Supabase 동기화 스크립트
 * 외부 패키지 설치 없이 Node.js 20+ 내장 fetch만으로 동작합니다.
 *
 * 필수 환경변수 (GitHub Actions Secrets):
 * - DATA_GO_KR_SERVICE_KEY    : 공공데이터포털 일반 인증키
 * - SUPABASE_URL              : 예) https://xxxx.supabase.co
 * - SUPABASE_SERVICE_ROLE_KEY : Supabase service_role secret key
 * - SYNC_MODE                 : 'all' | 'daily' | 'flights' | 'buses' | 'congestion' | 'subway'
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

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

/**
 * 해외(미국 Azure) GitHub Actions 러너에서 apis.data.go.kr 직접 접속 시
 * 정부 방화벽 연결 타임아웃(UND_ERR_CONNECT_TIMEOUT)이 발생하면,
 * 서울 리전(ap-northeast-2) Supabase DB의 service_role 전용 프록시 RPC로 자동 우회 호출합니다.
 */
async function fetchDataGoJson(targetUrl) {
  try {
    const res = await fetch(targetUrl, {
      signal: AbortSignal.timeout(8000),
      headers: { 'User-Agent': 'WayToAirportSync/1.0' },
    });
    if (res.ok) {
      return await res.json();
    }
  } catch (directErr) {
    console.log(` -> 직접 호출 타임아웃/제한 감지 (${directErr?.cause?.code || directErr.message}), 서울 리전(Supabase RPC) 경유 호출로 전환합니다...`);
  }

  const rpcRes = await fetch(`${supabaseUrl}/rest/v1/rpc/proxy_data_go_kr`, {
    method: 'POST',
    headers: {
      'apikey': supabaseServiceKey,
      'Authorization': `Bearer ${supabaseServiceKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ target_url: targetUrl }),
    signal: AbortSignal.timeout(30000),
  });

  if (!rpcRes.ok) {
    const errBody = await rpcRes.text();
    throw new Error(`서울 리전 RPC 경유 호출 실패 (${rpcRes.status}): ${errBody}`);
  }

  const rawText = await rpcRes.json();
  return typeof rawText === 'string' ? JSON.parse(rawText) : rawText;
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

function kstHyphenDate() {
  const ymd = kstDateString(0);
  return `${ymd.slice(0, 4)}-${ymd.slice(4, 6)}-${ymd.slice(6, 8)}`;
}

function normalizeHmList(rawMatches) {
  const seen = new Set();
  const out = [];
  for (const raw of rawMatches) {
    const m = String(raw).trim().match(/^(\d{1,2}):(\d{2})$/);
    if (!m) continue;
    let hh = parseInt(m[1], 10);
    const mm = m[2];
    if (hh === 24) hh = 0;
    if (hh < 0 || hh > 23) continue;
    const hm = `${String(hh).padStart(2, '0')}:${mm}`;
    if (!seen.has(hm)) {
      seen.add(hm);
      out.push(hm);
    }
  }
  return out;
}

function stripTags(html) {
  return String(html || '')
    .replace(/<br\s*\/?>/gi, ' ')
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/gi, ' ')
    .replace(/&amp;/gi, '&')
    .replace(/\s+/g, ' ')
    .trim();
}

// ---------------------------------------------------------------------------
// 운수사 공식 홈페이지 노선별 직결 URL 매핑 및 정류장별 출발 시간표 파서
// ---------------------------------------------------------------------------
const AIRPORT_LIMO_CAT_MAP = {
  '6001': '1',
  '6002': '2',
  '6003': '74',
  '6004': '10',
  '6005': '13',
  '6007': '14',
  '6008': '65',
  '6010': '16',
  '6011': '17',
  '6012': '18',
  '6013': '19',
  '6014': '20',
  '6015': '21',
  '6016': '22',
  '6017': '77',
  '6018': '66',
  '6019': '25',
  'N6000': '26',
  'N6002': '80',
};

const SEOUL_AIRBUS_ROUTES = new Set([
  '6006',
  '6009',
  '6020',
  '6200',
  '6300',
  '6500',
  '6600',
]);

const KLIMOUSINE_ROUTES = new Set([
  '6701',
  '6702',
  '6703',
  '6705A',
  'N6701',
  'N6703',
]);

const CALT_ROUTE_MAP = {
  '6100': { page: '01.php', code: '6100' },
  '6100-1': { page: '01-1.php', code: '6100_1' },
  '6101': { page: '02.php', code: '6101' },
  '6102': { page: '03.php', code: '6102' },
  '6103': { page: '04.php', code: '6103' },
  '6104': { page: '07.php', code: '6104' },
};

function resolveDirectOfficialRouteUrl(shortNo, region, company) {
  const no = String(shortNo || '').toUpperCase().replace(/^A(?=\d{4})/, '');
  if (AIRPORT_LIMO_CAT_MAP[no]) {
    return {
      url: `https://www.airportlimousine.co.kr/sub/sub01.php?cat_no=${AIRPORT_LIMO_CAT_MAP[no]}`,
      label: `공항리무진 ${shortNo}번 공식 시간표`,
    };
  }
  if (no === 'N6001' || no === '6030') {
    return {
      url: 'https://www.airportlimousine.co.kr/sub/sub01.php?cat_no=26',
      label: `공항리무진 ${shortNo}번 공식 시간표`,
    };
  }
  if (SEOUL_AIRBUS_ROUTES.has(no)) {
    return {
      url: `https://www.seoulairbus.com/ko/bus/${no}`,
      label: `서울공항리무진 ${no}번 공식 시간표`,
    };
  }
  if (KLIMOUSINE_ROUTES.has(no) || no === '6705' || no === '6705B') {
    const target = no.startsWith('6705') ? '6705A' : no;
    return {
      url: `https://www.klimousine.com/bus/limousine.php?bus_no=${target}#inner`,
      label: `K리무진 ${shortNo}번 공식 시간표`,
    };
  }
  if (CALT_ROUTE_MAP[no]) {
    return {
      url: `https://www.calt.co.kr/limousine/${CALT_ROUTE_MAP[no].page}`,
      label: `한국도심공항 ${shortNo}번 공식 시간표`,
    };
  }
  if (/^(N?4[0124]00(-\d)?)$/i.test(no) || String(company).includes('경기공항리무진')) {
    return {
      url: 'http://ggairportbus.co.kr/timetable/incheon-time/',
      label: `경기공항리무진 ${shortNo}번 공식 시간표`,
    };
  }
  if (no === '6770') {
    return {
      url: 'https://www.letskorail.com/ebizprd/EbizPrdPassKtxAirportView.do',
      label: '코레일 KTX광명역 6770번 공식 시간표',
    };
  }
  if (/^[A-Z]?\d+/.test(no)) {
    return {
      url: `https://m.map.kakao.com/actions/searchView?q=${encodeURIComponent(`공항버스 ${shortNo}`)}`,
      label: `${shortNo}번 노선 실시간 · 최신 운행정보`,
    };
  }
  return {
    url: `https://m.search.naver.com/search.naver?query=${encodeURIComponent(`인천공항버스 ${shortNo} 시간표`)}`,
    label: `${shortNo} 노선 최신 시간표 확인`,
  };
}

/** 1) (주)공항리무진 (6001~6019, N6000, N6002) 정류장별 공식 시간표 파싱 */
async function parseAirportLimousineRoute(busNo, catNo) {
  try {
    const pageUrl = `https://www.airportlimousine.co.kr/sub/sub01.php?cat_no=${catNo}`;
    const res = await fetch(pageUrl, { headers: { 'User-Agent': 'Mozilla/5.0' } });
    if (!res.ok) return [];
    const html = await res.text();

    // 공항방면 PC 목록 구간만 추출
    const startIdx = html.indexOf('<!-- 공항방면 -->');
    const endIdx = html.indexOf('<!-- 시내방면 -->');
    const outboundSection = startIdx >= 0
      ? html.slice(startIdx, endIdx > startIdx ? endIdx : undefined)
      : html;
    const mobileIdx = outboundSection.indexOf('class="bus-route-m"');
    const pcOnly = mobileIdx > 0 ? outboundSection.slice(0, mobileIdx) : outboundSection;

    const stopEntries = [];
    const seenIds = new Set();
    for (const m of pcOnly.matchAll(/go_zido\(['"](\d+)['"][^)]*\)[^>]*>([\s\S]*?)<\/a>/g)) {
      const idx = m[1];
      const stopName = stripTags(m[2]);
      if (!stopName || stopName.includes('인천공항') || seenIds.has(idx)) continue;
      seenIds.add(idx);
      stopEntries.push({ idx, stopName });
    }

    const stopsResult = [];
    const batchSize = 6;
    for (let i = 0; i < stopEntries.length; i += batchSize) {
      const chunk = stopEntries.slice(i, i + batchSize);
      const chunkParsed = await Promise.all(
        chunk.map(async ({ idx, stopName }) => {
          try {
            const r = await fetch('https://www.airportlimousine.co.kr/route/time_tables_ajax.php', {
              method: 'POST',
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
                'Referer': pageUrl,
              },
              body: `idx=${encodeURIComponent(idx)}`,
            });
            if (!r.ok) return null;
            const frag = await r.text();
            const spotMatch = frag.match(/<div class="spot">[\s\S]*?<ul>([\s\S]*?)<\/ul>/i);
            if (!spotMatch) return null;
            const times = normalizeHmList(spotMatch[1].match(/\d{1,2}:\d{2}/g) || []);
            if (!times.length) return null;
            return { stop: stopName, times };
          } catch {
            return null;
          }
        })
      );
      for (const item of chunkParsed) {
        if (item) stopsResult.push(item);
      }
    }
    return stopsResult;
  } catch (e) {
    console.warn(`[공항리무진 파싱 경고] ${busNo}: ${e.message}`);
    return [];
  }
}

/** 2) 서울공항리무진 (6006, 6009, 6020, 6200, 6300, 6500, 6600) 정류장별 공식 시간표 파싱 (Next.js RSC 전체 정류장 추출) */
async function parseSeoulAirbusRoute(busNo) {
  try {
    const res = await fetch(`https://www.seoulairbus.com/ko/bus/${busNo}`, {
      headers: { 'User-Agent': 'Mozilla/5.0' },
    });
    if (!res.ok) return [];
    const html = await res.text();

    const nextChunks = [...html.matchAll(/self\.__next_f\.push\(\[1,"([\s\S]*?)"\]\)/g)]
      .map((m) => {
        try {
          return JSON.parse(`"${m[1]}"`);
        } catch {
          return '';
        }
      })
      .join('\n');

    const dirIdx = nextChunks.indexOf('"direction":"to_airport"');
    if (dirIdx >= 0) {
      const stopsKeyIdx = nextChunks.indexOf('"stops":[', dirIdx);
      if (stopsKeyIdx >= 0) {
        const arrStart = stopsKeyIdx + '"stops":'.length;
        let depth = 0;
        let inStr = false;
        let esc = false;
        let arrEnd = -1;
        for (let i = arrStart; i < nextChunks.length; i++) {
          const ch = nextChunks[i];
          if (inStr) {
            if (esc) esc = false;
            else if (ch === '\\') esc = true;
            else if (ch === '"') inStr = false;
          } else {
            if (ch === '"') inStr = true;
            else if (ch === '[') depth++;
            else if (ch === ']') {
              depth--;
              if (depth === 0) {
                arrEnd = i + 1;
                break;
              }
            }
          }
        }
        if (arrEnd > arrStart) {
          const stopsArr = JSON.parse(nextChunks.slice(arrStart, arrEnd));
          const result = [];
          const seen = new Set();
          for (const st of stopsArr) {
            const stopName = String(st?.names?.ko || st?.name || '').trim();
            if (!stopName || stopName.includes('인천공항') || seen.has(stopName)) continue;
            const rawTimes = st?.timetable?.weekday || st?.timetable?.weekend || [];
            const times = normalizeHmList(rawTimes);
            if (times.length > 0) {
              seen.add(stopName);
              result.push({ stop: stopName, times });
            }
          }
          if (result.length > 0) return result;
        }
      }
    }

    const blocks = html.split('<h3 class="text-lg font-bold text-neutral-900">').slice(1);
    const stopsResult = [];
    const seenStops = new Set();

    for (const block of blocks) {
      const nameEnd = block.indexOf('</h3>');
      if (nameEnd < 0) continue;
      const stopName = stripTags(block.slice(0, nameEnd));
      if (!stopName) continue;
      if (stopName.includes('인천공항')) break;

      const depIdx = block.indexOf('출발 시각');
      if (depIdx < 0) continue;
      const ulMatch = block.slice(depIdx).match(/<ul[^>]*>([\s\S]*?)<\/ul>/i);
      if (!ulMatch) continue;
      const times = normalizeHmList(ulMatch[1].match(/\d{1,2}:\d{2}/g) || []);
      if (times.length > 0 && !seenStops.has(stopName)) {
        seenStops.add(stopName);
        stopsResult.push({ stop: stopName, times });
      }
    }
    return stopsResult;
  } catch (e) {
    console.warn(`[서울공항리무진 파싱 경고] ${busNo}: ${e.message}`);
    return [];
  }
}

/** 5) 경기공항리무진 (4000, 4100, 4200, 4400, N4000 등) 정류장별 공식 시간표 파싱 */
async function parseGyeonggiAirportLimousineAll() {
  const byRoute = new Map();
  try {
    const res = await fetch('http://ggairportbus.co.kr/timetable/incheon-time/', {
      headers: { 'User-Agent': 'Mozilla/5.0' },
    });
    if (!res.ok) return byRoute;
    const html = await res.text();
    const blocks = html.split(/class="station__name-2[^"]*"/i).slice(1);

    for (const block of blocks) {
      const chunk = block.slice(0, 6000);
      const nameMatch = chunk.match(/<h3[^>]*>([\s\S]*?)<\/h3>/i);
      const numMatch = chunk.match(/class="station__number-2[^"]*"[^>]*>([\s\S]*?)<\/h6>/i);
      const tableMatch = chunk.match(/class="time__table-2[^"]*"[\s\S]*?<table[^>]*>([\s\S]*?)<\/table>/i);
      if (!nameMatch || !numMatch || !tableMatch) continue;

      const stopName = stripTags(nameMatch[1]);
      if (!stopName || stopName.includes('인천공항')) continue;

      const routeTokens = stripTags(numMatch[1])
        .split(/[,/\s]+/)
        .map((s) => s.trim().toUpperCase().replace(/^A(?=\d{4})/, ''))
        .filter(Boolean);
      const times = normalizeHmList(tableMatch[1].match(/\d{1,2}:\d{2}/g) || []);
      if (!times.length) continue;

      const upsertStop = (key) => {
        if (!byRoute.has(key)) byRoute.set(key, []);
        const list = byRoute.get(key);
        const ex = list.find((e) => e.stop === stopName);
        if (ex) ex.times = normalizeHmList([...ex.times, ...times]);
        else list.push({ stop: stopName, times });
      };

      for (const key of routeTokens) {
        upsertStop(key);
        const base = key.match(/^(\d{4})-\d+$/);
        if (base) upsertStop(base[1]);
      }
    }
  } catch (e) {
    console.warn(`[경기공항리무진 파싱 경고]: ${e.message}`);
  }
  return byRoute;
}

/** 3) K리무진 (6701, 6702, 6703, 6705A, N6701, N6703) 정류장별 공식 시간표 파싱 */
async function parseKlimousineRoute(busNo) {
  try {
    const res = await fetch('https://www.klimousine.com/inc/ajax.php', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'Referer': `https://www.klimousine.com/bus/limousine.php?bus_no=${busNo}`,
        'X-Requested-With': 'XMLHttpRequest',
      },
      body: `mode=limousine_Time&bus_num=${encodeURIComponent(busNo)}&LANG=KOR`,
    });
    if (!res.ok) return [];
    const html = await res.text();

    // 공항행(좌측 테이블)만 파싱
    const leftIdx = html.indexOf('bus__cont-left');
    const rightIdx = html.indexOf('bus__cont-right');
    const section = leftIdx >= 0
      ? html.slice(leftIdx, rightIdx > leftIdx ? rightIdx : undefined)
      : html;

    const theadMatch = section.match(/<thead>([\s\S]*?)<\/thead>/i);
    const tbodyMatch = section.match(/<tbody>([\s\S]*?)<\/tbody>/i);
    if (!theadMatch || !tbodyMatch) return [];

    const headers = [...theadMatch[1].matchAll(/<th[^>]*>([\s\S]*?)<\/th>/gi)].map((m) =>
      stripTags(m[1])
    );
    // 첫 컬럼은 '순번'
    if (headers.length < 2) return [];
    const stopCols = headers.slice(1).map((name) => ({ stop: name, rawTimes: [] }));

    for (const tr of tbodyMatch[1].matchAll(/<tr[^>]*>([\s\S]*?)<\/tr>/gi)) {
      const tds = [...tr[1].matchAll(/<td[^>]*>([\s\S]*?)<\/td>/gi)].map((m) => stripTags(m[1]));
      for (let c = 0; c < stopCols.length && c < tds.length; c++) {
        const hm = tds[c].match(/\d{1,2}:\d{2}/);
        if (hm) stopCols[c].rawTimes.push(hm[0]);
      }
    }

    return stopCols
      .filter((col) => col.stop && !col.stop.includes('인천공항'))
      .map((col) => ({
        stop: col.stop,
        times: normalizeHmList(col.rawTimes),
      }))
      .filter((col) => col.times.length > 0);
  } catch (e) {
    console.warn(`[K리무진 파싱 경고] ${busNo}: ${e.message}`);
    return [];
  }
}

/** 4) 한국도심공항 CALT (6100, 6100-1, 6101, 6102, 6103, 6104) 정류장별 공식 시간표 파싱 */
async function parseCaltRoute(busNo, cfg) {
  try {
    const pageUrl = `https://www.calt.co.kr/limousine/${cfg.page}`;
    const res = await fetch(pageUrl, { headers: { 'User-Agent': 'Mozilla/5.0' } });
    if (!res.ok) return [];
    const html = await res.text();

    const lineIdx = html.indexOf('class="bus__line"');
    if (lineIdx < 0) return [];
    const lineSection = html.slice(lineIdx, lineIdx + 18000);

    const stopEntries = [];
    const seen = new Set();
    for (const m of lineSection.matchAll(/map_show2?\(\s*'[^']*'\s*,\s*'[^']*'\s*,\s*'[^']*'\s*,\s*'([^']+)'\s*,\s*'([^']*)'/g)) {
      const stNm = stripTags(m[1]);
      const arsId = m[2].trim();
      if (!stNm) continue;
      if (stNm.includes('인천공항')) break;
      const key = `${stNm}|${arsId}`;
      if (seen.has(key)) continue;
      seen.add(key);
      stopEntries.push({ stNm, arsId });
    }

    const stopsResult = [];
    for (const { stNm, arsId } of stopEntries) {
      try {
        const r = await fetch('https://www.calt.co.kr/inc/ajax.realtime_Map.php', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
            'Referer': pageUrl,
            'X-Requested-With': 'XMLHttpRequest',
          },
          body: `mode=limousine&stNm=${encodeURIComponent(stNm)}&arsId=${encodeURIComponent(arsId)}&bus_no=${encodeURIComponent(cfg.code)}`,
        });
        if (!r.ok) continue;
        const frag = await r.text();
        const rawTimes = [];
        for (const row of frag.matchAll(/<th>(\d{1,2})<\/th>\s*<td>([\s\S]*?)<\/td>/gi)) {
          const hh = row[1].padStart(2, '0');
          for (const em of row[2].matchAll(/<em>(\d{1,2})<\/em>/gi)) {
            rawTimes.push(`${hh}:${em[1].padStart(2, '0')}`);
          }
        }
        const times = normalizeHmList(rawTimes);
        if (times.length > 0) {
          stopsResult.push({ stop: stNm, times });
        }
      } catch {
        // 개별 정류장 실패 무시
      }
    }
    return stopsResult;
  } catch (e) {
    console.warn(`[한국도심공항 파싱 경고] ${busNo}: ${e.message}`);
    return [];
  }
}

async function fetchAllOfficialCityTimetables() {
  console.log(' -> 주요 운수사 공식 홈페이지 정류장별 출발 시간표 파싱 시작...');
  const map = new Map();

  for (const [busNo, catNo] of Object.entries(AIRPORT_LIMO_CAT_MAP)) {
    const parsed = await parseAirportLimousineRoute(busNo, catNo);
    if (parsed.length > 0) map.set(busNo.toUpperCase(), parsed);
  }
  for (const busNo of SEOUL_AIRBUS_ROUTES) {
    const parsed = await parseSeoulAirbusRoute(busNo);
    if (parsed.length > 0) map.set(busNo.toUpperCase(), parsed);
  }
  for (const busNo of KLIMOUSINE_ROUTES) {
    const parsed = await parseKlimousineRoute(busNo);
    if (parsed.length > 0) map.set(busNo.toUpperCase(), parsed);
  }
  for (const [busNo, cfg] of Object.entries(CALT_ROUTE_MAP)) {
    const parsed = await parseCaltRoute(busNo, cfg);
    if (parsed.length > 0) map.set(busNo.toUpperCase(), parsed);
  }
  const ggMap = await parseGyeonggiAirportLimousineAll();
  for (const [busNo, parsed] of ggMap.entries()) {
    if (parsed.length > 0 && !map.has(busNo.toUpperCase())) {
      map.set(busNo.toUpperCase(), parsed);
    }
  }

  let totalStops = 0;
  for (const list of map.values()) totalStops += list.length;
  console.log(` -> 공식 홈페이지 파싱 완료: ${map.size}개 핵심 노선 / 총 ${totalStops}개 시내 정류장 출발 시간표 확보!`);
  return map;
}

async function supabaseUpsert(table, rows, onConflictCols) {
  if (!rows.length) return;
  const chunkSize = 200;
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

  for (let page = 1; page <= 8; page++) {
    const url = buildDataGoUrl(
      '/B551177/StatusOfPassengerFlightsDSOdp/getPassengerDeparturesDSOdp',
      { lang: 'K', numOfRows: 1000, pageNo: page, type: 'json' }
    );
    let data;
    try {
      data = await fetchDataGoJson(url);
    } catch (e) {
      console.warn(`주간 운항 페이지 ${page} 조회 실패:`, e.message);
      break;
    }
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

  const liveUrl = buildDataGoUrl(
    '/B551177/StatusOfPassengerFlightsOdp/getPassengerDeparturesOdp',
    { from_time: '0000', to_time: '2400', lang: 'K', numOfRows: 2000, pageNo: 1, type: 'json' }
  );
  try {
    const liveData = await fetchDataGoJson(liveUrl);
    const liveItems = extractItems(liveData);
    for (const item of liveItems) {
      const parsed = parseFlightItem(item, todayYmd);
      if (parsed) {
        const key = `${parsed.flight_id}|${parsed.schedule_date}|${parsed.dep_time}`;
        rowMap.set(key, parsed);
      }
    }
  } catch (e) {
    console.warn('실시간 운항편 보조 조회 경고:', e.message);
  }

  const rows = Array.from(rowMap.values());
  const yesterdayYmd = kstDateString(-1);
  await supabaseDeleteByFilter('flight_departures', `schedule_date=lte.${yesterdayYmd}`);
  await supabaseUpsert('flight_departures', rows, 'flight_id,schedule_date,dep_time');
  console.log(` -> 여객 출발편 ${rows.length}건 Upsert 완료!`);
}

function parseFlightItem(item, fallbackDate) {
  const flightId = String(item.flightId || '').trim().toUpperCase();
  const rawTime = String(item.scheduleDateTime || '').trim();
  if (!flightId || rawTime.length < 4) return null;

  let scheduleDate = fallbackDate;
  let hmRaw = rawTime;
  if (rawTime.length >= 12) {
    scheduleDate = rawTime.slice(0, 8);
    hmRaw = rawTime.slice(8, 12);
  } else if (rawTime.length === 4) {
    hmRaw = rawTime;
  }

  const depTime = `${hmRaw.slice(0, 2)}:${hmRaw.slice(2, 4)}`;
  const termId = String(item.terminalid || item.terminalId || 'P01');
  const terminal = termId === 'P03' ? 'T2' : 'T1';

  return {
    flight_id: flightId,
    schedule_date: scheduleDate,
    dep_time: depTime,
    airline: String(item.airline || '항공사').trim(),
    destination: String(item.airport || '해외').trim(),
    airport_code: String(item.airportCode || '').trim(),
    terminal,
    checkin_counter: String(item.chkinrange || '미배정').trim(),
    gate: String(item.gatenumber || '-').trim(),
    remark: String(item.remark || '예정').trim(),
    updated_at: new Date().toISOString(),
  };
}

async function syncBuses() {
  console.log('[2] 인천공항 전체 공항버스 정보 + 공식 시간표 동기화 시작...');
  const [data, officialTimetables] = await Promise.all([
    fetchDataGoJson(
      buildDataGoUrl('/B551177/BusInformation/getBusInfo', {
        numOfRows: 500,
        pageNo: 1,
        type: 'json',
      })
    ),
    fetchAllOfficialCityTimetables(),
  ]);
  const items = extractItems(data);
  const rowMap = new Map();
  const areaMap = { '1': '서울', '2': '경기', '3': '인천' };
  const updatedDateStr = kstHyphenDate();

  for (const item of items) {
    const busNo = String(item.busnumber || item.busNo || '').trim();
    if (!busNo) continue;

    const isNight = /^N\d+/i.test(busNo) || busNo.includes('심야');
    const region = isNight ? '심야' : (areaMap[String(item.area || '')] || '지방');
    const routeInfo = String(item.routeinfo || '').trim();

    const fareMatch = String(item.adultfare || '').replace(/,/g, ' ').match(/\d{3,6}/);
    let fare = fareMatch ? parseInt(fareMatch[0], 10) : 17000;
    if (fare < 1000 || fare > 100000) fare = 17000;

    const cleanHm = (v, fb) => {
      const m = String(v || '').match(/(\d{2}):?(\d{2})/);
      return m ? `${m[1]}:${m[2]}` : fb;
    };

    const firstBus = cleanHm(item.toawfirst || item.t1endfirst, isNight ? '00:10' : '04:30');
    const lastBus = cleanHm(item.toawlast || item.t1endlast, isNight ? '03:50' : '20:30');

    const times = String(item.t1wdayt || '').match(/\d{4}/g) || [];
    let intervalMin = 35;
    if (times.length >= 3) {
      const toM = (s) => parseInt(s.slice(0, 2), 10) * 60 + parseInt(s.slice(2, 4), 10);
      const span = Math.abs(toM(times[times.length - 1]) - toM(times[0]));
      if (span > 0) {
        intervalMin = Math.max(12, Math.min(120, Math.round(span / (times.length - 1))));
      }
    }

    const stopsList = routeInfo
      .split(',')
      .map((s) => s.trim())
      .filter((s) => s && !s.startsWith('인천공항'));
    const summaryStops = stopsList.slice(0, 4).join(' · ');
    const cleanNoMatch = busNo.match(/^([A-Za-z]?\d+(?:-\d+)?[A-Za-z]?)/);
    const shortNo = cleanNoMatch ? cleanNoMatch[1] : busNo;
    const stationName = summaryStops ? summaryStops : `${region} 공항버스`;
    const company = String(item.cpname || '').trim();

    const upperShort = shortNo.toUpperCase();
    const cityStopTimetables =
      officialTimetables.get(upperShort) ||
      (upperShort === '6705' || upperShort === '6705B'
        ? officialTimetables.get('6705A')
        : null) ||
      [];

    const directLink = resolveDirectOfficialRouteUrl(shortNo, region, company);

    const apiActualMeta = JSON.stringify({
      stops: routeInfo,
      t1Weekday: String(item.t1wdayt || '').trim(),
      t1Weekend: String(item.t1wt || '').trim(),
      t2Weekday: String(item.t2wdayt || '').trim(),
      t2Weekend: String(item.t2wt || '').trim(),
      t1RideLo: String(item.t1ridelo || '').trim(),
      t2RideLo: String(item.t2ridelo || '').trim(),
      company,
      shortNo,
      updatedAt: updatedDateStr,
      officialUrl: directLink.url,
      officialLabel: directLink.label,
      cityTimetables: cityStopTimetables,
    });

    rowMap.set(busNo.toUpperCase(), {
      bus_no: busNo,
      region,
      station_name: stationName,
      bus_type: String(item.busclass || '공항버스').trim(),
      fare,
      first_bus: firstBus,
      last_bus: lastBus,
      interval_min: intervalMin,
      route_info: apiActualMeta,
      updated_at: new Date().toISOString(),
    });
  }

  const rows = Array.from(rowMap.values());
  await supabaseUpsert('airport_buses', rows, 'bus_no');
  console.log(` -> 전국 인천공항버스 ${rows.length}개 전 노선(공식 홈페이지 정류장별 파싱 시간표 포함) Upsert 완료!`);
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
  const data = await fetchDataGoJson(url);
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

function parseTagoDepTimeToHm(rawDepTime) {
  const s = String(rawDepTime ?? '').trim().padStart(6, '0');
  if (!/^\d{4,6}$/.test(s)) return null;
  let hh = parseInt(s.slice(0, 2), 10);
  const mm = parseInt(s.slice(2, 4), 10);
  if (hh === 24) hh = 0;
  if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return null;
  return `${String(hh).padStart(2, '0')}:${String(mm).padStart(2, '0')}`;
}

async function tryFetchTagoStationTimes(stationName, lineName, isExpress) {
  try {
    const kwUrl = buildDataGoUrl(
      '/1613000/SubwayInfoService/getKwrdFndSubwaySttnList',
      {
        subwayStationName: stationName.replace(/역$/, ''),
        numOfRows: 30,
        pageNo: 1,
        _type: 'json',
      }
    );
    const kwJson = await fetchDataGoJson(kwUrl);
    const candidates = extractItems(kwJson);
    if (!candidates.length) return null;

    const targetRouteToken = lineName.includes('공항') ? '공항' : '9호선';
    const matched = candidates.find((c) =>
      String(c.subwayRouteName || '').includes(targetRouteToken)
    );
    if (!matched || !matched.subwayStationId) return null;

    const fetchDayTimes = async (dailyTypeCode) => {
      const schUrl = buildDataGoUrl(
        '/1613000/SubwayInfoService/getSubwaySttnAcctoSchdulList',
        {
          subwayStationId: matched.subwayStationId,
          dailyTypeCode,
          upDownTypeCode: 'D',
          numOfRows: 300,
          pageNo: 1,
          _type: 'json',
        }
      );
      const schJson = await fetchDataGoJson(schUrl);
      const items = extractItems(schJson);
      const rawHms = [];
      for (const it of items) {
        const endName = String(it.endSubwayStationNm || '');
        if (lineName.includes('공항') && endName && !endName.includes('인천공항')) {
          continue;
        }
        if (isExpress && lineName.includes('공항') && String(it.subwayRouteName || '').includes('일반')) {
          continue;
        }
        const hm = parseTagoDepTimeToHm(it.depTime);
        if (hm) rawHms.push(hm);
      }
      return normalizeHmList(rawHms).sort();
    };

    const [weekdayTimes, weekendTimes] = await Promise.all([
      fetchDayTimes('01'),
      fetchDayTimes('02'),
    ]);

    if (weekdayTimes.length < 8) return null;
    return {
      weekdayTimes,
      weekendTimes: weekendTimes.length >= 6 ? weekendTimes : weekdayTimes,
    };
  } catch {
    return null;
  }
}

async function syncSubway() {
  console.log('[4] 수도권 전철 · 공항철도(AREX) 주간 시간표 DB 동기화 시작...');
  const assetPath = path.resolve(
    __dirname,
    '../../app/assets/data/metro_subway_network.json'
  );
  const rawJson = fs.readFileSync(assetPath, 'utf8');
  const dataset = JSON.parse(rawJson);
  const baseTimetables = Array.isArray(dataset.timetables)
    ? dataset.timetables
    : [];
  const updatedDateStr = kstHyphenDate();

  const rows = [];
  let liveRefreshedCount = 0;

  for (const t of baseTimetables) {
    let weekdayTimes = Array.isArray(t.weekdayTimes) ? t.weekdayTimes : [];
    let weekendTimes = Array.isArray(t.weekendTimes) ? t.weekendTimes : [];
    let sourceLabel = 'official_baseline';

    const liveTago = await tryFetchTagoStationTimes(
      t.stationName,
      t.lineName,
      Boolean(t.isExpress)
    );
    if (liveTago) {
      weekdayTimes = liveTago.weekdayTimes;
      weekendTimes = liveTago.weekendTimes;
      sourceLabel = 'data_go_kr_tago_live';
      liveRefreshedCount++;
    }

    const firstTrain = weekdayTimes[0] || t.firstTrain || '05:20';
    const lastTrain =
      weekdayTimes[weekdayTimes.length - 1] || t.lastTrain || '23:40';

    rows.push({
      station_key: t.stationKey,
      station_name: t.stationName,
      line_name: t.lineName,
      direction: t.direction || '인천공항2터미널행',
      is_express: Boolean(t.isExpress),
      ride_min_t1: Number(t.rideMinT1) || 50,
      ride_min_t2: Number(t.rideMinT2) || 57,
      fare_t1: Number(t.fareT1) || 4450,
      fare_t2: Number(t.fareT2) || 5050,
      first_train: firstTrain,
      last_train: lastTrain,
      weekday_times: weekdayTimes,
      weekend_times: weekendTimes,
      transfer_info: {
        lineId: t.lineId || '',
        source: sourceLabel,
        updatedAt: updatedDateStr,
      },
      updated_at: new Date().toISOString(),
    });
  }

  await supabaseUpsert('subway_timetables', rows, 'station_key');
  console.log(
    ` -> 지하철 · 공항철도 시간표 ${rows.length}개 역사 DB Upsert 완료! (실시간 API 갱신 ${liveRefreshedCount}건 / 기준일 ${updatedDateStr})`
  );
}

async function main() {
  if (syncMode === 'all' || syncMode === 'daily' || syncMode === 'congestion') {
    await syncCongestion();
  }
  if (syncMode === 'all' || syncMode === 'daily' || syncMode === 'buses') {
    await syncBuses();
  }
  if (syncMode === 'all' || syncMode === 'daily' || syncMode === 'flights') {
    await syncFlights();
  }
  if (syncMode === 'all' || syncMode === 'subway' || syncMode === 'weekly') {
    await syncSubway();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
