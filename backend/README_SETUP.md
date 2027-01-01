# 🛠️ 운영자용 무료 데이터 파이프라인 세팅 가이드 (Supabase + GitHub Actions)

일반 사용자는 API 키를 전혀 몰라도 앱을 설치하자마자 실시간 항공편·공항버스·출국장 혼잡도를 조회할 수 있도록, **운영자 1명이 무료 한도 안에서 데이터를 주기적으로 수집·배포하는 구조**입니다.

---

## 1단계: 공공데이터포털 무료 API 4종 신청 (즉시 자동승인)
[공공데이터포털(data.go.kr)](https://www.data.go.kr) 로그인 후 아래 4개 API를 **활용신청**합니다 (동일한 **일반 인증키 1개**로 모두 호출됩니다).
1. `인천국제공항공사_여객편 주간 운항 현황`
2. `인천국제공항공사_여객편 운항현황(다국어)`
3. `인천국제공항공사_버스정보`
4. `인천국제공항공사_출국장 혼잡도 조회`
5. *(선택 · 주간 전철 시간표 실시간 보강)* `국토교통부_(TAGO)_지하철정보` (미신청 시에도 공식 공항철도·9호선 급행 기준 시간표가 주 1회 자동 적재됩니다.)

---

## 2단계: Supabase 무료 프로젝트 생성 및 테이블 세팅
1. [Supabase](https://supabase.com)에서 무료 프로젝트를 생성합니다.
2. 좌측 메뉴 **SQL Editor**에 들어가 [`backend/supabase_schema.sql`](./supabase_schema.sql) 파일 내용을 붙여넣고 **Run**을 클릭합니다. (지하철 시간표 초기 데이터를 즉시 적재하려면 [`backend/seed_subway_timetables.sql`](./seed_subway_timetables.sql) 도 이어서 실행하거나 GitHub Actions에서 `mode: subway`를 1회 실행하세요. 이후 매주 월요일 새벽 03:30 KST에 주 1회 자동 갱신됩니다.)
   * RLS(Row Level Security)가 자동 적용되어 앱에 내장될 `anon` 키로는 **읽기(SELECT)만 가능**하고 외부인의 데이터 수정/삭제는 100% 차단됩니다.
3. **Project Settings → API**에서 아래 3가지 값을 확인합니다:
   * `Project URL` (`https://xxxx.supabase.co`)
   * `anon public` 키 *(Flutter 앱 빌드용 읽기 전용 키)*
   * `service_role secret` 키 *(GitHub Actions 동기화 전용 비밀 키 — 앱에는 절대 넣지 마세요)*

---

## 3단계: GitHub 공개 Repo 생성 및 Secrets 등록
1. `C:\Users\epiph\way-to-airport` 폴더를 GitHub **Public Repository**로 푸시합니다. (Public Repo는 GitHub Actions가 무제한 무료입니다.)
2. GitHub Repo의 **Settings → Secrets and variables → Actions → New repository secret**에 아래 3개를 등록합니다:
   * `DATA_GO_KR_SERVICE_KEY`: 공공데이터포털 일반 인증키
   * `SUPABASE_URL`: Supabase Project URL
   * `SUPABASE_SERVICE_ROLE_KEY`: Supabase `service_role` 키
3. GitHub Repo 상단 **Actions** 탭 → `Sync Incheon Airport Data to Supabase` → **Run workflow (`mode: all`)** 버튼을 한 번 눌러 초기 데이터가 Supabase에 들어오는지 확인합니다. 이후에는 스케줄러가 알아서 자동 갱신합니다!

---

## 4단계: Flutter 앱에 운영자 Supabase 읽기 전용 URL·Anon 키 연결
[`app/lib/config/app_config.dart`](../app/lib/config/app_config.dart) 의 `defaultSupabaseUrl`과 `defaultSupabaseAnonKey`에 값을 입력하거나, 배포 빌드 시 아래처럼 주입하면 됩니다.

```powershell
cd C:\Users\epiph\way-to-airport\app
flutter build apk --release --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```
