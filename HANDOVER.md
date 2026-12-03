# BUILD147 추가 검증 — ChatGPT (2026-12-03)
- 기준 main: `f430df7523f18306f6127a19313651898f092365`; BUILD146 ZIP으로 다운그레이드하지 않음.
- 브랜치: `ai/chatgpt/build147-release-verification`. 변경은 공통 양식 회귀 테스트와 검증 기록에 한정. 앱/양식/단가/패키지/버전 변경 없음.
- BUILD146 원본 ZIP SHA256: `b56299e4d902d47e1622932c33f4f2542b68b18a6feece9f10ff8705fc397d94`.
- 기계 HWPX 7개, `lib/hwpx_exporter.dart`, `lib/krc_excel_standard.dart`는 BUILD146과 바이트 동일.
- Flutter 3.44.8 고정: lockfile 강제 의존성 설치, analyze 0 issues, 전체 210 tests PASS. 독립 검토 후 2개 조사별 소계·총계 범위 검증을 강화하고 신규 6개 테스트 재통과.
- 전기/건축 실제 HWPX 생성 및 XML 내용, 공종별 위치 분리, 원본 저장자료 불변 확인. Excel 10시트, 미확정 금액 공란, 총괄표의 순공사비 총계 연결/재계산 플래그 검증.
- 기존 main CI `47054440322` 성공(해당 실행의 APK 단계는 skipped). APK·추가 CI 결과 및 로컬 로그는 이 작업의 최종 검증 보고서 참조.
- 현재 소스의 제한적 키 파일명/토큰 패턴 검사에서 해당 패턴 검출 없음. 전체 이력/개인정보/단가 및 양식 공개권한 검토 완료를 의미하지 않음.
- 사용자 응답: 원본 키 위치를 모름. 지정 작업/다운로드 폴더에서 FieldOne 원본 키 미발견. Secrets 및 production environment의 실제 등록/보호 상태는 현재 연결에서 읽기 불가하여 미확인. 값 조회/노출 안 함.
- 정식 배포·공개전환·main 병합은 수행하지 않음. 원본 키/기존 설치 APK 인증서 대조와 실기기 데이터 보존 업데이트 검증 필요. 테스트 APK는 `.notebooktest` 전용으로 정식 배포 불가.

# BUILD147 인수인계 (최신 - Gemini)
- 작업자(AI): Gemini
- 기준 버전 / 커밋 SHA: BUILD146 (`0.9.6+146`) / `4a6fcfb6ce5f72bc92c1779f1b74a894314f2a95`
- 최종 후보 버전 / 권장 브랜치: BUILD147 (`0.9.6+147`) / `ai/gemini/build147-validation` (PR #5: `https://github.com/ninkuk92/FieldOne/pull/5`)
- 주요 검증 커밋: `ed61094c12843952baa9615b8d2d359429975826`
- 수정 파일:
  - 버전/빌드/검증/문서: `pubspec.yaml`, `BUILD147_APK_BUILDER.ps1`, `00_START_APK_BUILD.cmd`, `01_FINAL_UPDATE_APK_BUILD.cmd`, `VALIDATE_SOURCE_6_PASSES.py`, `AGENTS.md`, `HANDOVER.md`, `CHANGELOG.md`, `KNOWN_ISSUES.md`, `BUILD147_VALIDATION_REPORT.txt`
  - Dart 정적 분석(85건 -> 0건) 수정: `lib/main.dart`, `lib/review/review_ui.dart`, `lib/review/review_engine.dart`, `lib/price_catalog.dart`, `lib/discipline_export_adapter.dart`, `lib/building/building_cost.dart`, `lib/building/building_rules.dart`, `lib/building/building_ui.dart`, `lib/electrical/panel_pricing.dart`, `lib/electrical/panel_ui.dart`, `lib/electrical/work_pricing.dart`, `lib/electrical/work_ui.dart`, `test/electrical_draft_test.dart`, `test/electrical_panel_test.dart`, `test/r01_approval_settings_test.dart`, `test/r02_brief_report_test.dart`, `test/r03_multi_facility_test.dart`
- 검증 결과:
  - 1차(소스 구조·의존성·원본 양식 무결성): PASS (`VALIDATE_SOURCE_6_PASSES.py` 6/6, `check_collaboration.py`, `check_update.py` 26건, `check_ci.py` 15건, `assets/hwpx/*.hwpx` SHA-256 불변 확인)
  - 2차(Flutter 정적 분석/컴파일): PASS (CI Run `47023538808` — `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings`: **No issues found!** 0 error / 0 warning / 0 info)
  - 3차(자동 테스트·회귀 검증): PASS (CI Run `47023538808` — `flutter test --no-pub`: **204 tests passed**)
  - 4차(HWPX·Excel 출력 및 금액 검증): PASS (전기·건축 샘플 HWPX XML/패키지 검증 및 Excel 10시트 LibreOffice Calc 수식 재계산 오류 0건, 총괄표-순공사비 금액 100% 일치 확인)
  - 5차(테스트 APK 빌드·패키지·자산 번들): PASS (CI Run `47025897616` `workflow_dispatch` `build_apk=true`, `target_abi=universal` -> `FieldOne-test-apk-universal-47025897616` / `app-debug.apk` 162,764,346 bytes, SHA-256 `ddb1efebe1b19e971f0bd0d4bff7bd5af813043c6fd42b70ad46ce72cddd2471`, ABI `arm64-v8a/armeabi-v7a/x86_64`, 원본 HWPX 7종·`krc_ci.png`·`price_catalog_2026.json` 포함 확인. 단, 테스트 디버그 서명(`.notebooktest`)이며 정식 릴리스 서명은 미수행)
  - 6차(업데이트·백업·데이터 보존): 정적 PASS (`check_update.py` 26건, `update_service_test.dart` 및 `FieldOne-Releases` 공개 저장소 0건 확인; 실기기 Android 설치/업데이트 검증 NOT RUN)
- 미해결/미완료: Android 실기기 설치·업데이트·카카오 위성도 실동작 검증, 사용자 승인 후 `main` 병합 및 원본 서명키를 이용한 정식 APK 릴리스.

# BUILD145 인수인계 (최신)
- BUILD144 ZIP 기준, CI 속도 최적화만 변경. 앱 업무 로직·Android 설치/백업 및 자산 보존.
- main 조회 결과 BUILD141. 아직 이 후보를 GitHub에 반영하지 않음. 전체 소스 별도 브랜치 반영 후 PR 필요.
- 일반 PR/main은 전체 정적/analyze/test, 수동 APK 요청 시 추가 APK 생성. 정식 배포 게이트 보존.
- 실제 Flutter/Android 빌드 및 캐시 효과는 CI에서 확인 필요.

## BUILD144 이전 기록
# AI 작업 인수인계

- 기준: BUILD143 공동개발 ZIP → BUILD144 (0.9.6+144) 업데이트 후보.
- 이번 작업: `lib/update/fieldone_update_service.dart`, `lib/main.dart` 첫 화면, Android 설치/백업 브리지, `UpdateBackup.kt`, GitHub `release.yml`, 배포 스크립트 및 테스트. 기존 공종별 조사·산출·양식·단가 원본 유지.
- 실제 저장소 main은 이전 조회 시 BUILD141. BUILD144 ZIP을 별도 브랜치에 전체 반영하고 diff 검토. main 직접 덮어쓰기 금지.
- 정적 검사, Python manifest fixture 및 Kotlin/JVM 백업 테스트 실행. Flutter SDK/Android 실기기/원본 서명 환경 부재. 실제 CI/APK 검증 미실행.
- 정식 배포는 별도 공개 APK 배포 저장소 `ninkuk92/FieldOne-Releases`를 전제로 함. 자료 공개 승인, GitHub protected environment/서명 비밀 설정, 최초 수동 설치 필요. 저장소 및 비밀값을 이 작업에서 생성하지 않음.
- 다음: CI 전체 실행 → 테스트 APK 기본 기능 검수 → 원본 서명으로 BUILD144 설치 → 검증된 BUILD145 시험 배포로 업데이트/백업/권한/취소/서명 불일치 검수. 정식 공개는 사용자가 승인한 뒤에만 진행.
- 완전히 종료된 앱의 백그라운드 확인 및 전체 자동 복원은 미구현. 설치 전 백업 ZIP을 별도 승인된 위치에 내보낼 수 있음. 기존 HWPX/Excel 일치 등 미해결 사항은 KNOWN_ISSUES 참조.

## 매 작업 기록 양식
- 작업자(AI), 브랜치, 시작 SHA, PR URL:
- 사용자 요청 및 변경 범위:
- 수정 파일과 이유:
- 검증 1~5 결과(명령·결과·미실행 사유):
- 미해결 항목 및 다음 작업:
- 사용자 승인/교차 검토 여부:

## BUILD146 최신 후보
BUILD145 ZIP 기준. 기계 HWPX/Excel 원본과 기계 출력 경로 유지. 전기·건축 공통 출력 adapter 추가. Flutter 미실행, 회귀 테스트와 실기기 검수 필수. GitHub main 조회는 BUILD141이며 새 소스 미반영.
