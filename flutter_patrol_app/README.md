# 상리주공 스마트폰 순찰 관제 Android Flutter 앱

`mobile_guard_dark.html`과 동일한 기능 및 다크 테마를 네이티브 Android Flutter로 구현한 순찰앱입니다.

## 주요 기능
- **서버 주소 설정 및 저장**: 내부 HTTP (`http://192.168.0.10:5000`) 및 HTTPS 도메인/Cloudflare 접속코드 지원
- **토큰 인증 헤더 자동 포함**: `X-Patrol-Token`, `Authorization: Bearer <token>`, `X-Patrol-App`
- **4개 하단 탭**: 차량 조회(4자리 숫자 자판) / 불법주차 / 방문차량 / 민원 처리(`viewComplaints` 권한이 있을 때만 표시, 전자서명 패드 PNG Base64 포함)
- **오프라인 캐시**: `SharedPreferences`에 차량·불법주차·방문차량·민원 데이터 자동 캐시
- **HTTP 내부망 허용**: `AndroidManifest.xml`에 `INTERNET` 권한 및 `android:usesCleartextTraffic="true"` 포함

## PC에 Android Studio 없이 APK 빌드하기 (GitHub Actions)
1. GitHub에 새 저장소(Repository)를 만들고 이 프로젝트 파일을 업로드합니다.
2. GitHub 저장소 상단의 **Actions** 탭 → **Build Android Patrol APK** 워크플로를 선택하고 **Run workflow**를 클릭합니다.
3. 빌드가 완료되면 하단 **Artifacts** 목록에서 `sangri-patrol-android-apk`를 다운로드하여 압축을 풀고 `app-release.apk`를 안드로이드 스마트폰에 설치합니다.
