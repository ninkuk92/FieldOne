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
