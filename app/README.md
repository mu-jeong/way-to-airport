# 공항가는길 (Way to Airport)

인천공항 출국자를 위한 **집 출발 역산 스케줄 · 정제 공항버스 공식 시간표 · 출국장 대기 현황 · 맞춤 체크리스트 · 탑승권/입국서류 오프라인 보관함** 앱입니다.

## 스토어 출시 빌드 가이드

### 1. Android (Google Play Store)
1. 업로드 키스토어 생성 후 `app/android/key.properties` 파일을 작성합니다 (`key.properties`와 `*.jks`는 `.gitignore`에 의해 제외됩니다).
   ```properties
   storePassword=<비밀번호>
   keyPassword=<키 비밀번호>
   keyAlias=upload
   storeFile=<키스토어 경로.jks>
   ```
2. Play Console 업로드용 App Bundle(`.aab`) 빌드:
   ```powershell
   cd app
   flutter build appbundle --release
   ```
   생성 경로: `app/build/app/outputs/bundle/release/app-release.aab`

### 2. iOS (Apple App Store)
- `ios/Runner/Info.plist`에 한글 앱 이름(`공항가는길`) 및 사진 보관함 접근 권한 안내(`NSPhotoLibraryUsageDescription`)가 반영되어 있습니다.
- macOS 환경에서 `flutter build ipa --release`로 아카이브를 생성해 App Store Connect에 업로드합니다.
