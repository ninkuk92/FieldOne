# FieldOne BUILD143 — GitHub 공동개발 시작 안내

이 소스는 사용자 제공 BUILD142의 수정 후보입니다. 정적 검증만 완료되었으며 실제 APK는 미생성입니다.

## 최초 1회 GitHub 반영 (기존 main 보호)

실제 확인된 저장소: https://github.com/ninkuk92/FieldOne (비공개). 조회 시 main은 0.9.6+141이었으므로 BUILD143 전체 소스를 별도 브랜치에 반영해야 합니다.

1. GitHub Desktop에서 저장소를 새 폴더에 Clone 합니다. 작업 중인 변경이 없는지 확인합니다.
2. Current Branch → New Branch → `ai/chatgpt/build143-baseline` 생성 (main 기반).
3. 이 ZIP을 별도 폴더에 모두 압축 해제합니다. 그 안의 전체 파일/폴더를 Clone 폴더에 복사합니다. `.github`, `.gitignore`, `.flutter-version` 등 숨김 항목도 포함합니다. Clone 폴더의 `.git`은 건드리지 않습니다. 서명키, 실제 현장 데이터는 복사하지 않습니다.
4. 기존 `BUILD141_APK_BUILDER.ps1`은 BUILD143 빌더로 대체되었으므로 Clone 폴더에서 해당 파일만 제거합니다. 그 외 기존 파일은 임의 삭제하지 않습니다. Changes에서 diff를 검토합니다.
5. Commit → Publish branch → Create Pull Request. GitHub Actions에서 `Flutter tests and Android APK` 결과를 확인합니다. CI 성공과 교차 검토 전 main에 merge하지 않습니다.
6. Actions 실행 결과의 Artifacts에서 테스트 APK ZIP을 내려받아 압축을 해제합니다. 기존 앱과 별도 패키지로 설치됩니다. 실제 설치/출력 검증 후 정식 배포 여부를 결정합니다.

GitHub의 Settings → Branches/Rulesets에서 main 직접 변경 제한 및 CI 성공 요구를 설정하는 것을 권장합니다. 이 패키지 자체로 서버의 보호 규칙을 활성화할 수는 없습니다.

## AI 작업 인수인계

ChatGPT 또는 Gemini에게 다음과 같이 지시합니다.

> FieldOne GitHub 저장소의 최신 main/작업 브랜치와 AGENTS.md, HANDOVER.md, KNOWN_ISSUES.md를 읽어. 요청한 기능만 수정하고 기존 기능을 유지해. 별도 브랜치와 PR을 만들고 CI 결과, 변경 파일, 남은 문제를 기록해. 승인 전 main에 병합하지 마.

예시: 전기 Excel 금액에 천 단위 콤마를 넣고 소수점 표시를 없애되 원본 숫자·수식은 유지해. 관련 회귀 테스트를 추가하고 GitHub에 PR을 만들어.

Gemini도 해당 저장소의 쓰기 권한 또는 인증된 Git 작업 환경이 있어야 직접 커밋할 수 있습니다. 두 AI의 사용 한도는 별개이며 자동으로 서로에게 작업이 전달되지는 않습니다.

## PC에서 직접 빌드
- `00_START_APK_BUILD.cmd`: 테스트 APK (별도 앱).
- `01_FINAL_UPDATE_APK_BUILD.cmd`: 원본 서명키 보유 시 정식 서명 APK. 서명/실기기 검증 후에만 설치.
- Flutter 3.44.8 / Java 17 / Android SDK 필요. 실패 시 생성 로그 확인.

기존 README/BUILD 기록은 이력이며, 최신 시작 안내는 이 문서입니다.
