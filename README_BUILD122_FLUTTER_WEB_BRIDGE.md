# 필드원 Flutter BUILD122: 웹우선 + 기존 네이티브 통합

## 포함 기능

- Flutter 기본 프로젝트와 기존 기계/전기/건축 조사/일위대가/Excel/HWPX 기능 유지
- 첫 화면 최상단에 웹 현장조사 바로가기 카드 추가
- Flutter WebView에서 https://fieldon-survey.vercel.app 열기
- Android 시스템 브라우저 열기 네이티브 채널(`field_report/file_opener`: `openWebsite`) 추가
- 외부 브라우저에서 웹 HWPX/XLSX 다운로드 기능 이용
- 이메일 `mailto:`를 앱 공유 패널로 연결(자동 이메일 전송 아님)
- Android 디버그 빌드는 `.notebooktest` suffix로 기존 앱과 별도 설치

## 웹/앱 구현 차이

- 기존 네이티브 Flutter 입력은 기존 BUILD121의 기능 집합을 유지
- v13 보수작업 선택, 전체 단가 후보, 건의/수정 요청은 **웹사이트 기능**이며 Flutter 네이티브 코드로 아직 1:1 이식되지 않음
- WebView는 온라인 사이트를 열 뿐이므로, 웹의 v13 배포가 선행되어야 화면에서 보임
- WebView/Chrome/Flutter native의 조사 DB는 서로 독립. JSON 수동 백업/복원 권장
- Android WebView는 blob 다운로드와 `<input type=file>` 업로드에 기기별 차이: 파일 생성은 Chrome에서 권장

## 빌드

1. `01_환경확인.bat` (Flutter SDK/Android SDK/JDK)
2. `02_테스트APK_만들기.bat` -> `FieldOne_BUILD122_TEST.apk`
3. `03_실기기_테스트.bat` 또는 APK 파일 직접 설치

Windows 요구사항: Flutter SDK 3.44 계열, Android Studio의 Android SDK, JDK 17. `flutter doctor` 참조.

## 새 노트북에서 앱이 실행되지 않을 때

- 실행 스크립트 결과 또는 `verification_logs/BUILD122_APK_BUILD.log`를 첨부
- Java 25 관련 오류면 JDK 17을 설치하고 `flutter config --jdk-dir="<jdk17 path>"` 설정
- 인증 오류가 나면 Android SDK license: `flutter doctor --android-licenses`
- 코드 분석 실패면 로그를 먼저 수정한 뒤 APK 빌드. 실패를 건너뛰고 배포하지 않음

## 검증 범위

코드/Android 설정/스크립트는 정적 검사했음. 이 실행 환경에는 Flutter SDK가 없으므로 `flutter analyze`, `flutter test`, `flutter build apk`, 실기기 앱 실행 **미검증**. 이 프로젝트는 완성 APK가 아니라 빌드할 수 있도록 준비한 **소스 프로젝트**임.
