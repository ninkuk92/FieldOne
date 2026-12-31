## BUILD147 — Gemini 검증 및 정적 개선 후보
- 기준: `ai/chatgpt/build146-integration` (`4a6fcfb6ce5f72bc92c1779f1b74a894314f2a95`).
- 불필요한 `dart:typed_data` 중복 import 2건 및 미사용 private 함수 3건(`_specPowerKw`, `_conveyorWeightTonFromName`, `_showReport`) 제거, 버전 `0.9.6+147` 동기화.
- 기계 HWPX/Excel 원본 양식 및 단가/조사 스키마 변경 없음. GitHub CI(`flutter.yml`) 및 실기기 검증은 비공개 저장소 권한/서명키 확인 후 수행.

## BUILD145 CI 규칙
PR/main push는 정적 검사 및 Flutter 전체 analyze/test. APK는 Actions → FieldOne CI → Run workflow에서 별도 요청. 검증 단계 4는 생략이 아니라 APK 요청 시 필수이며, 정식 배포는 기존 전체 게이트 유지. AI 작업은 PR을 열어 검증한다.

# FieldOne 공통 AI 개발 규칙 (ChatGPT · Gemini · Claude · Pickle)

## 작업 순서
1. GitHub의 실제 최신 `main`과 대상 PR/브랜치의 커밋 SHA를 확인하고 `HANDOVER.md`, `KNOWN_ISSUES.md`, `CHANGELOG.md`를 먼저 읽는다. 이미 시작된 작업은 해당 브랜치를 이어받되 두 AI가 동시에 쓰지 않는다.
2. 새 작업은 `ai/chatgpt/<topic>` 또는 `ai/gemini/<topic>` 브랜치를 최신 main에서 생성한다. 수정 요구와 영향을 받는 파일, 확인할 테스트를 기록한다. main 직접 수정, force push, 기존 작업 삭제 금지.
3. 요구 범위만 최소 수정한다. 공종별 저장자료, 조사번호, 사진, 단가 출처, 기존 출력 양식 및 산출식 보존. 버전 변경 시 pubspec 및 표시/Windows 빌드 설정을 동기화한다. 기존 테스트는 삭제하거나 무력화하지 않는다.
4. 아래 검증 단계의 실제 결과와 로그를 기록한다. 실패하거나 실행할 수 없으면 명시하고 성공으로 기록하지 않는다.
5. 변경 파일과 이유, 테스트 결과, 남은 이슈를 HANDOVER에 기록하고 CHANGELOG를 갱신한다. PR을 만들어 다른 AI에게 검토 요청한다. 사용자 승인과 CI 성공 전 main 병합 및 정식 배포 금지.

## 공통 교차검토
- AI_REVIEW.md와 대상 PR 댓글을 공통 기준으로 사용한다. 검토자는 최신 SHA, 파일·함수, 재현, 확인/미확인을 구분한다.
- 다른 검토자의 제안은 독립 검증 후 반영한다. 동시 코드 수정은 피하고, 각 변경 후 인수인계를 갱신한다.
- 실제 현장자료·개인정보·인증정보는 공유하지 않는다. 직접 실시간 연결이 없는 검토자는 PR을 읽고 댓글로 회신한다.

## 5단계 검증
- 1: `python VALIDATE_SOURCE_6_PASSES.py` 및 `python scripts/check_collaboration.py` 및 `python scripts/check_update.py` (자료/경로/버전/보호 정적 확인).
- 2: `flutter pub get --enforce-lockfile` 및 `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` (오류 차단, 경고 보고).
- 3: `flutter test --no-pub` (전체, 변경 기능 회귀 테스트 추가).
- 4: `flutter build apk --debug --no-pub` 및 CI 아티팩트 확인 (기존 앱과 별도 테스트 패키지).
- 5: 실제 설치 후 요구 기능, 기존 데이터, 출력물 확인 및 다른 AI의 diff 검토. 실기기 확인 불가 시 사용자에게 체크 항목 전달.

## 수정 위치 안내
- 기계/기타 UI·Excel: `lib/main.dart`, `lib/facility_logic.dart`, `lib/pump_repair_catalog.dart`.
- 공통 Excel 서식: `lib/krc_excel_standard.dart`; 전기: `lib/electrical/electrical_integrated_excel.dart`, `panel_excel_exporter.dart`; 건축: `lib/building/building_excel.dart`.
- 건축 산출/조사: `lib/building/`; 전기 산출/조사: `lib/electrical/`.
- HWPX: `lib/hwpx_exporter.dart`, `assets/hwpx/`; 미리보기: `lib/discipline_report.dart`, `lib/estimate_preview_page.dart`.
- 지도: `lib/kakao_map_service.dart`, `lib/kakao_satellite_map_page.dart`, `lib/survey_location_map.dart`.
- 단가: `assets/data/price_catalog_2026.json`, `lib/price_catalog.dart`.

Excel 표시 변경 시 숫자 타입/수식/금액 원본을 유지하고, 서식 변경 전후 실제 워크북의 시트/셀/수식/숫자 형식을 비교한다. 저장자료나 단가 원본, HWPX 템플릿, Android applicationId 및 원본 서명키를 임의 변경하지 않는다. 서명키, API 비밀값, 실제 조사정보는 GitHub에 올리지 않는다. 테스트 APK와 정식 APK를 혼동하지 않는다. 온라인 업데이트 활성화는 사용자 승인 및 동일 서명 검증 후 별도 작업으로 한다.

## 정식 업데이트 규칙
- `README_BUILD144_UPDATE.md`의 배포 전제와 원본 서명 인증서 검증을 반드시 유지한다.
- 정식 APK 저장소로의 게시만 허용하며, 사용자 공개 승인 전 릴리스 실행 금지. 비공개 소스·실제 현장자료·서명키·토큰을 배포 저장소에 올리지 않는다. APK 자체 포함 단가·양식의 공개 가능 여부도 승인받는다.
- 앱의 stable 채널은 테스트/구버전/잘못된 서명 APK를 받지 않도록 한다. 버전 증가는 pubspec, 첫 화면, 빌더, 자동 검사 파일을 동기화한다.

## BUILD146 — 기계 출력 양식 변경 금지 (사용자 확정)
- 기계 HWPX 원본, 결재란, 사진대지 및 기계 Excel의 10개 시트, 열, 병합, 인쇄설정, 수식을 변경하지 않는다. 전기·건축은 데이터 매핑으로 동일 생성기를 호출한다. 새 양식을 작성하거나 원본을 바꾸지 않는다. 미확정 가격은 임의 산출 금지.
