# 필드원 Flutter BUILD121 / 웹 v13 연결 패치

- 기존 BUILD121 FIX09 전체 프로젝트에 `lib/fieldone_web_page.dart` 추가
- 프로젝트 목록 상단 AppBar의 🌐 웹 현장조사 버튼으로 Vercel 홈페이지 열기
- https://fieldon-survey.vercel.app 사이트에 최신 웹 v13을 먼저 배포해야 웹 v13 기능이 보입니다.
- 메일 링크는 기존 `share_plus` 공유시트를 열며, 전송은 사용자가 직접 실행해야 합니다.
- **중요:** WebView 저장공간은 Chrome 및 기존 네이티브 Flutter 조사 DB와 별도입니다. 자동 동기화하지 않습니다.
- WebView의 blob 기반 HWPX/XLSX 다운로드는 Android 기기별 제한이 있을 수 있습니다. Chrome을 사용해 출력하세요.
- 해당 파일은 소스 통합본이며 현재 작업 환경에 Flutter SDK가 없어 `flutter analyze`, `flutter test`, APK 빌드를 실행하지 못했습니다.
- PC에서 반드시 `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --debug`를 실행해 검증해 주세요.
- 기존 사용자에게 설치된 APK의 서명/패키지 ID를 바꾸지 않도록 주의하세요.
