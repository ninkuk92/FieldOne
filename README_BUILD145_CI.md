# BUILD145 GitHub 빌드 속도 최적화

기준: BUILD144 자동 업데이트 ZIP. 앱 업무 기능 및 업데이트/백업/설치 로직은 그대로 보존.

## 사용 방법
1. 전체 BUILD145 소스를 비공개 `ninkuk92/FieldOne`의 새 브랜치에 반영하고 PR 생성. 현재 main은 BUILD141로 확인되었으므로 일부 파일만 복사하지 말 것. 원본/개인 조사 데이터 및 서명키 업로드 금지.
2. PR과 main push는 오프라인 검사, `flutter pub get --enforce-lockfile`, `flutter analyze`, 전체 `flutter test`만 실행. AI 브랜치에는 PR을 열어야 자동 검사 실행.
3. 테스트 APK가 필요하면 GitHub Actions → FieldOne CI → Run workflow → 대상 브랜치 → `build_apk` 체크. 수동 실행 메뉴는 workflow가 기본 브랜치에 존재해야 사용 가능. ABI는 기본 `universal`; 대부분의 최신 ARM64 안드로이드는 `arm64`, x86_64 에뮬레이터는 `x64`를 선택할 수 있으나 기기 ABI 확인 필수.
4. 성공한 실행의 Artifacts에서 APK ZIP 다운로드. 테스트 앱은 기존 `.notebooktest` 패키지 유지. 아티팩트는 14일 보관.
5. 정식 배포는 별도 `FieldOne stable release (approved only)` 수동 워크플로만 사용. BUILD144의 전체 검증, 사용자 공개 승인, 원본 서명키, protected environment, 인증서/패키지 검증을 유지. `README_BUILD144_UPDATE.md` 참조. 공개 배포 금지 상태는 변경하지 않음.

## 속도 개선
- 일반 수정 때 APK 미생성, AI 브랜치 push 및 PR 중복 제거.
- PR/main/수동 실행별 concurrency로 이전 동일 작업 취소; 수동 APK는 자동 검증에 의해 취소되지 않음.
- Flutter SDK와 pub 캐시 명시, APK 단계 Gradle User Home 캐시. 서명 단계 Gradle 캐시는 읽기 전용. 캐시는 GitHub 정책과 브랜치 범위에 따름.
- 첫 빌드 및 캐시 미스는 여전히 오래 걸릴 수 있음. GitHub Actions에서 실제 소요시간 비교 필요. 캐시를 위해 테스트·서명 검증을 건너뛰지 않음.

## 검증
`python3 VALIDATE_SOURCE_6_PASSES.py`, `python3 scripts/check_collaboration.py`, `python3 scripts/check_update.py`, `python3 scripts/check_ci.py`. 실제 Flutter/Android CI와 실기기 검증은 별도 필요.
