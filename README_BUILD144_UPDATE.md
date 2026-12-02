# FieldOne BUILD144 — 정식 업데이트 설정 및 검증 안내

**후보 버전 0.9.6+144. 소스 코드 패키지이며 APK 생성·정식 배포는 아직 하지 않았습니다.**

## 1. 앱에서 바뀐 내용
- 첫 화면에 업데이트 카드: 현재 버전, 최신 확인 상태, 업데이트 버튼, 백업 내보내기.
- 정식 앱 시작 시, 앱으로 복귀했을 때(이전 확인 후 5분 경과), 실행 중 1시간마다 최신 정식 릴리스 확인. 첫 화면에서 신규 버전 발견 시 알림 표시. 종료 상태의 백그라운드 확인/OS 알림은 미구현입니다.
- 사용자가 다운로드 및 설치를 누르면 진행률과 재시도 횟수 표시. 오류 시 최대 3회 다운로드 시도, 이후 수동 재시도. 완료 파일은 크기와 SHA-256 검증 후만 재사용. 앱 데이터는 서버로 전송하지 않습니다.
- 설치 전에 현재 프로젝트를 저장하고 모든 SharedPreferences 값과 앱 내부 `app_flutter`, `files`, `shared_prefs`, `databases` 파일을 ZIP으로 백업합니다. 사진과 생성한 HWPX/Excel 파일 등 앱 내부 자료 포함. 캐시와 과거 업데이트 백업은 제외합니다. 사용자가 별도로 외부 저장소에 저장한 파일은 포함하지 않습니다.
- ZIP 엔트리를 읽어 CRC/크기 검증한 후 성공한 백업만 최근 3개 보관합니다. 첫 화면 `백업 내보내기`로 최신 백업을 승인된 장소에 별도 보관할 수 있습니다. 전체 자동 복원 기능은 아직 없습니다. 앱 삭제/데이터 초기화 시 내부 백업도 사라질 수 있으므로 외부 보관 권장.
- APK의 패키지명, 높은 versionCode, 기존 설치 앱과 동일한 인증서를 Android에서 검사. 백업/검증 실패 시 설치 중단. Android 8 이상에서 필요하면 앱의 알 수 없는 출처 설치 허용 화면으로 이동합니다. 설정 후 앱으로 돌아와 다시 `다운로드 및 설치`를 누르면 검증된 APK를 재사용합니다. 설치는 사용자 승인 필요.
- 테스트 APK의 ID는 `com.example.field_report_mvp.notebooktest`, 정식 앱 ID는 기존 `com.example.field_report_mvp`입니다. 테스트 앱에는 정식 채널 설치를 차단하고 기존 조사자료와 분리합니다.

## 2. GitHub 최초 반영
- 소스: `https://github.com/ninkuk92/FieldOne` (비공개). 기존 main과 버전이 다를 수 있으므로 GitHub Desktop 등에서 clone 후 `ai/chatgpt/build144-updater` 브랜치를 만들고 ZIP 전체를 숨김 파일 포함 복사합니다. `.git`과 원본 서명키는 건드리지 않습니다. 구버전 `BUILD141_APK_BUILDER.ps1`/`BUILD143_APK_BUILDER.ps1` 등 대체된 빌더만 diff 확인 후 제거합니다. 실제 자료나 비밀값은 커밋하지 않습니다.
- PR을 생성하고 GitHub Actions `FieldOne CI`의 analyze/test/debug APK 빌드를 모두 확인합니다. CI 성공과 사용자 승인 전 main 병합하지 않습니다.
- GitHub 저장소의 branch protection/ruleset에서 main 직접 변경 제한 및 CI 성공 요구를 별도로 설정합니다. 이 ZIP은 GitHub 서버 설정을 바꾸지 않습니다.

## 3. 정식 배포 저장소와 서명 준비 (최초 1회)
앱이 확인할 주소는 `https://api.github.com/repos/ninkuk92/FieldOne-Releases/releases/latest` 입니다. **이 저장소는 이 작업에서 만들지 않았으며, 실제 연결도 검증하지 않았습니다.**

1. 공사 내부 단가·문서양식 등 앱에 내장된 자료가 외부 배포 가능한지 확인합니다. APK 파일도 내부 내용을 추출할 수 있으므로 소스가 비공개라는 이유만으로 공개하면 안 됩니다. 승인된 경우에만 GitHub에서 `ninkuk92/FieldOne-Releases` 공개 저장소를 README 포함 생성합니다. 승인되지 않으면 이 워크플로를 실행하지 말고 인증된 내부 배포 서버로 변경해야 합니다.
2. 비공개 소스 저장소 `FieldOne` → Settings → Environments에서 `fieldone-production` 환경을 만듭니다. 가능한 경우 required reviewers, deployment branch `main` 제한을 설정합니다. 플랜에서 지원하지 않는 보호 기능은 사용자 승인 후 수동 실행 규칙으로 관리합니다.
3. 해당 환경 Secrets에 아래 값을 직접 입력합니다. 절대 채팅, 소스, 공개 저장소 또는 APK에 넣지 않습니다. 서명 파일은 **기존 정식 APK에 사용한 원본**이어야 합니다. 새 키를 발급해도 기존 앱에 덮어쓰지 못합니다.

| Secret | 내용 |
|---|---|
| `FIELDONE_KEYSTORE_BASE64` | 기존 keystore 파일을 Base64로 변환한 값 |
| `FIELDONE_STORE_PASSWORD` | 원본 저장소 비밀번호 |
| `FIELDONE_KEY_ALIAS` | 원본 키 별칭 |
| `FIELDONE_KEY_PASSWORD` | 원본 키 비밀번호 |
| `FIELDONE_CERT_SHA256` | 기존 정식 APK의 `apksigner verify --print-certs` 결과 인증서 SHA-256 (APK 파일 SHA가 아님) |
| `FIELDONE_RELEASE_TOKEN` | 배포 저장소만 접근 가능한 fine-grained GitHub token, Contents: read/write. 조직 정책 준수 |

Windows PowerShell에서 원본 keystore를 Base64로 변환할 때 `[Convert]::ToBase64String([IO.File]::ReadAllBytes('C:\경로\원본.jks'))`를 사용하고 결과는 보호된 secret 입력에만 붙여넣습니다. GitHub Actions secret 크기 제한보다 큰 키는 별도 안전한 서명 방법을 마련해야 합니다.

## 4. 정식 배포 (승인 후 각 버전마다)
1. PR/CI 성공 및 실기기 검수 후 사용자가 main 병합을 승인합니다. 버전 코드는 항상 증가시킵니다.
2. Actions → `FieldOne stable release (approved only)` → Run workflow (main). 변경사항 `notes`를 입력하고 자료 외부 공개가 실제로 승인된 경우만 `public_distribution_approved` 체크. 보호 환경에서 배포 승인합니다.
3. CI가 정적 검사, Flutter analyze, 전체 test, debug APK 빌드를 통과해야 다음 단계가 실행됩니다. 원본 서명으로 release APK를 만들고 `apksigner`와 `aapt`로 인증서 및 패키지/버전을 검사합니다.
4. 정식 APK와 SHA-256/크기/변경사항이 포함된 `latest.json`을 별도 GitHub Releases에 초안으로 등록합니다. 릴리스 본문도 동일한 JSON으로 작성합니다. 업로드 검증 성공 후만 최신 정식 릴리스로 게시합니다. 기존 버전 덮어쓰기 및 자동 공개 실행은 금지됩니다. 실패한 초안은 원인을 확인한 뒤 수동 관리합니다.
5. 최초 BUILD144는 기존 앱과 동일한 서명으로 한 번 직접 설치해야 합니다. BUILD143의 Vercel 업데이트 경로는 그대로 남아 있으나 비활성화되어 있으며 새 GitHub 릴리스를 자동으로 찾지 못합니다. 이후 BUILD145 이상부터 이 업데이트 경로가 작동합니다.

## 5. 테스트 및 검수
- `python VALIDATE_SOURCE_6_PASSES.py`, `python scripts/check_collaboration.py`, `python scripts/check_update.py`
- `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings`, `flutter test --no-pub`, `flutter build apk --debug --no-pub`
- 백업 독립 JVM 검증: `kotlinc android/app/src/main/kotlin/com/example/field_report_mvp/UpdateBackup.kt scripts/tests/UpdateBackupTest.kt -include-runtime -d /tmp/fieldone_backup_test.jar` 후 `java -jar /tmp/fieldone_backup_test.jar` (Kotlin/JDK 설치 환경).
- 실제 Android: 기계/전기/건축/기타 조사 및 사진/위치도 저장 → BUILD144 동일 서명 설치 → BUILD145 검증된 릴리스로 앱 내 업데이트 → 데이터 비교, Excel/HWPX 기존 동작 확인. 테스트 앱/정식 앱 패키지 분리 확인.
- 네트워크 중단/재시도, 크기·SHA 불일치, 구버전/다른 서명 차단, 저장 공간 부족, 설치 승인 거부, 설치 권한 미허용, 백업 내보내기, 화면 복귀/주기 확인을 실기기에서 확인해야 합니다. 공개 전 별도 제한된 테스트 환경 권장.
- Windows `00_START_APK_BUILD.cmd`는 테스트 앱, `01_FINAL_UPDATE_APK_BUILD.cmd`는 원본 서명 정식 앱입니다.

Flutter SDK, Android 실기기, 원본 keystore, 배포 저장소가 없는 환경에서는 위 실제 컴파일/설치/배포를 완료했다고 표시하지 않습니다. 기존 Vercel 배포 파일은 이전 버전 호환용으로 비활성 상태를 유지합니다.
