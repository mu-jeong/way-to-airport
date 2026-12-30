# Google Play 업로드 키스토어(upload-keystore.jks) 및 key.properties 생성 스크립트
# 사용법: PowerShell에서 .\store_assets\google_play\create_upload_keystore.ps1 실행

$ErrorActionPreference = 'Stop'
$workspace = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$androidDir = Join-Path $workspace "app\android"
$keystorePath = Join-Path $androidDir "upload-keystore.jks"
$keyPropsPath = Join-Path $androidDir "key.properties"

if (Test-Path $keystorePath) {
    Write-Host "이미 키스토어 파일이 존재합니다: $keystorePath" -ForegroundColor Yellow
    exit 0
}

$pwPlain = Read-Host "새 업로드 키스토어 비밀번호를 입력하세요 (6자 이상, 분실 주의)"
if ($pwPlain.Length -lt 6) {
    Write-Error "비밀번호는 최소 6자 이상이어야 합니다."
}

$keytool = "keytool"
$javaHomeKeytool = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME "bin\keytool.exe" } else { "" }
$asJbrKeytool = "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"
if ($javaHomeKeytool -and (Test-Path $javaHomeKeytool)) {
    $keytool = $javaHomeKeytool
} elseif (Test-Path $asJbrKeytool) {
    $keytool = $asJbrKeytool
}

& $keytool -genkey -v `
    -keystore $keystorePath `
    -keyalg RSA -keysize 2048 -validity 10000 `
    -alias upload `
    -storepass $pwPlain -keypass $pwPlain `
    -dname "CN=WayToAirport, OU=Mobile, O=WayToAirport, L=Seoul, ST=Seoul, C=KR"

@"
storePassword=$pwPlain
keyPassword=$pwPlain
keyAlias=upload
storeFile=../upload-keystore.jks
"@ | Set-Content -Path $keyPropsPath -Encoding UTF8

Write-Host "`n완료! 키스토어($keystorePath)와 서명 설정($keyPropsPath)이 생성되었습니다." -ForegroundColor Green
Write-Host "이제 'cd app; flutter build appbundle --release'를 실행하면 정식 서명된 Play Store 업로드용 AAB가 빌드됩니다."
