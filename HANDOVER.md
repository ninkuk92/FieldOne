# BUILD149 후보 인수인계

- 화면·생성 파일·웹·업데이트 변경 및 재검토 결과: [FIELDONE_BUILD149_REVIEW.md](FIELDONE_BUILD149_REVIEW.md).
- 정식 서명/배포 및 main 병합은 별도 승인 대상입니다. 기존 자료와 원본 서식은 유지합니다.

# 문서·전기·건축 UX 통합 후보 (2026-12-31)
- 기준: PR #8, 58f2284b1f364c34523c5ee276cffb074169383f. BUILD148 표기와 기존 저장 형식·원본 양식은 유지합니다.
- 메인에서 기계·전기·건축 복명서/이메일 및 내역서/Excel 동선을 통일했습니다. 복명서는 요약임을 명시하고 실제 HWPX를 생성해 열기·공유·저장합니다.
- 전기 통합 내역은 전체/배전반/전동기·케이블 탭을 사용합니다. 연결되지 않은 조사와 수동 대조 대상을 구분하고 출력 전 확인합니다.
- 건축 입력 및 단가 대화상자에 간격을 추가했습니다. 조사별 위치도를 우선하며 여러 조사에는 공통 위치도를 임의로 붙이지 않습니다.
- 기계 내역 재산출 전 확인과 이력 보존, 견적자재 단가의 Excel 연결 및 미확정 표시를 점검합니다. Claude 재검토 결과는 AI_REVIEW.md 참조.
- 로컬 Flutter 3.44.8 analyze 이상 없음, 전체 243개 테스트와 정적 검사 4종 통과. 합성 HWPX의 내용·결재·사진 및 견적자재 Excel 연결을 확인했습니다.
- 실제 기기 설치·한글 앱 렌더링·이메일 앱 인계·기존 사용자 자료 업데이트는 미검증입니다. main 병합과 정식 배포는 별도 승인 전 진행하지 않습니다.

# PR #8 전기 조사·내역 교차검토 후보 (2026-12-31)
- 기준: BUILD148, main 9fdb416f04c2d0ae9a6e96462252de991e599e3a, PR #8 시작 4dc621e555937dc8ebae740d3533b76a82186d14. 버전/서명/기계 양식은 유지합니다.
- 수정: 조사 ID별 연결과 수동 중복 확인, 조사-내역 불일치 표시, 표준행 누락 표시, 기존 단가·추가행·기준 이력 보존, 미지정 번호 출력, 전기 모바일 동선.
- 교차 검토: Gemini 코드 검토, Claude Sonnet 독립 검토, Claude 지적에 대한 Gemini 재검토. Claude Opus 5.6 결과를 반영했고 Pickle 직접 응답은 미확인. 상세는 AI_REVIEW.md.
- 로컬 검증: Flutter 3.44.8 analyze 이상 없음, 전체 221개 테스트 통과, 정적 검사 4종 통과. PR CI는 별도로 확인합니다. Android SDK 없는 환경에서 APK 빌드는 미실행(빌드 명령은 SDK 부재로 실패). 실제 설치·기존자료 보존·HWPX·Excel 실기기 확인은 남았습니다.
- 다음: PR CI 확인, Pickle 의견은 근거 대조 후 반영, 테스트 APK 별도 생성 및 실제 기기 확인. main 병합·정식 배포는 승인 전 금지.

# BUILD148 기반 조사 UX 개선 후보 — ChatGPT (2026-12-13)
- 기준: main 9fdb416f04c2d0ae9a6e96462252de991e599e3a; 후보 브랜치 ai/chatgpt/simplify-survey-ux. 배포 버전은 검증 전이므로 0.9.6+148 유지.
- 전기: 조사 목록 우선, 신규/동일 조사 설비 추가, 기존 시설명/조사번호 재사용, 상세 편집 분리, 삭제/취소 확인, 기존 상태값 보존.
- 건축: 자동 조사번호 및 시설명, 동일 조사 보수공종 추가, 상세 단가 접기. 산출식 및 기존 데이터 키, 기계 코드와 원본 양식 변경 없음.
- 수정: lib/electrical/electrical_ui.dart, lib/building/building_ui.dart, test/survey_ux_candidate_test.dart, HANDOVER.md, CHANGELOG.md.
- 검증: 변경 문자열 일치 및 변경 범위 확인만 수행. Flutter analyze/test, APK, 실기기, 교차 검토는 미완료. PR CI 확인 및 승인 후 버전 동기화, 테스트 APK 생성. 정식 배포는 원본 서명키 복구 후 별도 승인.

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
