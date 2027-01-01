-- =====================================================================
-- '공항가는길' Supabase 무료 DB 스키마 & RLS 보안 설정
-- Supabase 대시보드 -> SQL Editor 에 전체 붙여넣기 후 [Run] 을 클릭하세요.
-- =====================================================================

-- 1. 인천공항 여객 출발 항공편 스케줄 테이블 (D+0 ~ D+6 주간 + 당일 실시간)
create table if not exists public.flight_departures (
  flight_id text not null,
  schedule_date text not null,      -- 'yyyyMMdd' (예: '20261230')
  dep_time text not null,           -- 'HH:mm'    (예: '13:35')
  airline text not null default '항공사',
  destination text not null default '국제선',
  airport_code text not null default '',
  terminal text not null default 'T1', -- 'T1' 또는 'T2'
  checkin_counter text not null default '미정',
  gate text not null default '-',
  remark text not null default '예정',
  updated_at timestamptz not null default now(),
  primary key (flight_id, schedule_date, dep_time)
);

create index if not exists idx_flight_departures_lookup
  on public.flight_departures (flight_id, schedule_date);

create index if not exists idx_flight_departures_date
  on public.flight_departures (schedule_date);

-- 2. 인천공항 공항버스 노선 정보 테이블
create table if not exists public.airport_buses (
  bus_no text primary key,
  region text not null default '서울',
  station_name text not null,
  bus_type text not null default '공항리무진',
  fare integer not null default 17000,
  first_bus text not null default '04:30',
  last_bus text not null default '20:30',
  interval_min integer not null default 30,
  route_info text not null default '',
  updated_at timestamptz not null default now()
);

-- 3. 인천공항 T1/T2 출국장 실시간 혼잡도 테이블
create table if not exists public.gate_congestions (
  gate_key text primary key,        -- 예: 'T1_2번 출국장'
  terminal text not null,           -- 'T1' 또는 'T2'
  gate_name text not null,
  wait_count integer not null default 0,
  updated_at timestamptz not null default now()
);

-- 4. 수도권 전철 · 공항철도(AREX) 역사별 공항 방면 시간표 테이블 (주 1회 자동 갱신)
create table if not exists public.subway_timetables (
  station_key text primary key,     -- 예: 'AREX_ALL_서울역', 'AREX_EXP_서울역', 'L9_EXP_신논현'
  station_name text not null,       -- 예: '서울역', '홍대입구', '김포공항'
  line_name text not null,          -- 예: '공항철도', '공항철도 직통', '9호선 급행'
  direction text not null default '인천공항2터미널행',
  is_express boolean not null default false,
  ride_min_t1 integer not null default 50,
  ride_min_t2 integer not null default 57,
  fare_t1 integer not null default 4450,
  fare_t2 integer not null default 5050,
  first_train text not null default '05:20',
  last_train text not null default '23:40',
  weekday_times jsonb not null default '[]'::jsonb,
  weekend_times jsonb not null default '[]'::jsonb,
  transfer_info jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create index if not exists idx_subway_timetables_station
  on public.subway_timetables (station_name);

-- =====================================================================
-- RLS (Row Level Security) 보안 정책
-- 앱에 포함되는 공개 anon 키로는 오직 읽기(SELECT)만 가능하며,
-- 데이터 추가/수정/삭제는 GitHub Actions의 service_role 키만 수행 가능합니다.
-- =====================================================================
alter table public.flight_departures enable row level security;
alter table public.airport_buses enable row level security;
alter table public.gate_congestions enable row level security;
alter table public.subway_timetables enable row level security;

drop policy if exists "Allow public read flight_departures" on public.flight_departures;
create policy "Allow public read flight_departures"
  on public.flight_departures for select
  to anon, authenticated
  using (true);

drop policy if exists "Allow public read airport_buses" on public.airport_buses;
create policy "Allow public read airport_buses"
  on public.airport_buses for select
  to anon, authenticated
  using (true);

drop policy if exists "Allow public read gate_congestions" on public.gate_congestions;
create policy "Allow public read gate_congestions"
  on public.gate_congestions for select
  to anon, authenticated
  using (true);

drop policy if exists "Allow public read subway_timetables" on public.subway_timetables;
create policy "Allow public read subway_timetables"
  on public.subway_timetables for select
  to anon, authenticated
  using (true);

-- 4. 해외 GitHub Actions 러너의 공공데이터포털 방화벽 타임아웃 우회용 서울 리전(ap-northeast-2) service_role 전용 RPC
create extension if not exists http with schema extensions;

create or replace function public.proxy_data_go_kr(target_url text)
returns text
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  resp extensions.http_response;
begin
  if target_url not like 'https://apis.data.go.kr/%' then
    raise exception 'Only apis.data.go.kr is allowed';
  end if;
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '25000');
  perform extensions.http_set_curlopt('CURLOPT_CONNECTTIMEOUT_MS', '15000');
  select * into resp from extensions.http_get(target_url);
  if resp.status < 200 or resp.status >= 300 then
    raise exception 'Upstream HTTP status %', resp.status;
  end if;
  return resp.content;
end;
$$;

revoke all on function public.proxy_data_go_kr(text) from public, anon, authenticated;
grant execute on function public.proxy_data_go_kr(text) to service_role;
