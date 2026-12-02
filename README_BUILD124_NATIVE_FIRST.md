# 필드원 Flutter BUILD124 (네이티브 우선)

## 이번 수정
- 앱 홈: **네이티브 출장·프로젝트 목록이 주 화면**. 웹사이트는 화면 맨 아래 '웹 현장조사 (별도 연결)' 보조 메뉴로 이동.
- 웹 버튼은 기본 브라우저로 열어 BUILD122의 내장 WebView 오류를 우회. 네이티브 기계·전기·건축 조사 및 HWPX/Excel 관련 소스는 그대로 보존.
- 기존 Flutter 보수적산 계산 소스(`lib/pump_repair_catalog.dart`, `lib/main.dart` 내 `_applyPumpRepairBasis`)는 변경하지 않음.
- Flutter 프로젝트 BUILD124 `0.9.6+124`.

## 웹 v14 별도 배포 필요
- `FieldOne_Web_PumpLabor_v14_Vercel.zip`의 `index.html`을 **기존** Vercel 프로젝트에 덮어쓴 후 `vercel.cmd --prod`.
- v14는 수중펌프 등 펌프의 보수공정별 직종 공량(2020.11) × 2026 통합자료 노임을 연결. 가정 유량의 시뮬레이션 금액은 총계 제외.
- 웹 Excel/HWPX 템플릿 자체는 v13 그대로 유지함.

## 노트북 Windows PowerShell에서 빌드
1. ZIP 압축 해제 후 `pubspec.yaml` 파일이 있는 이 프로젝트 폴더에서 PowerShell 실행.
2. `flutter pub get`
3. `flutter analyze`  (기존 경고/안내가 나올 수 있음. error 여부 확인)
4. `flutter build apk --debug` 또는 `powershell -ExecutionPolicy Bypass -File .\BUILD124_빌드.ps1`
5. APK 위치: `build\app\outputs\flutter-apk\app-debug.apk`
6. 에뮬레이터에서 설치: `& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s emulator-5554 install -r ".\build\app\outputs\flutter-apk\app-debug.apk"`
7. 기존 프로젝트/기계·전기·건축 화면을 먼저 확인하고 아래 '웹 현장조사' 버튼은 참고로만 테스트.

## 제약과 검증
- 이 실행환경에는 Flutter SDK/Android SDK가 없어 BUILD124의 APK 컴파일·기기 실행을 검증하지 못함. Windows 노트북에서 새로 빌드하여야 함.
- 기존 Flutter 앱의 데이터와 웹 브라우저 자료는 서로 자동 동기화되지 않음.
- 웹 v14의 보수적산 자동 노임 연결은 브라우저에서 공정 선택·금액·가정 유량 제외 동작까지 확인. 브라우저의 영구 자동저장은 임시 미지원 origin 시험환경에서 검증 불가.
- 2026 단가자료의 각 직종 금액은 제공받은 통합단가 DB '2026 표준단가표 / 노임' 항목을 사용. 기준월/특정 사업 적용 여부는 최종 확인 필요.
