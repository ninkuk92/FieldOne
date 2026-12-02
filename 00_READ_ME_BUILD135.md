# FieldOne BUILD135 — 노트북 APK 제작 및 수정 검증

## 수정 범위
- 건축 공종 → 손상유형 → 보수공법을 바꿀 때 이전 선택값이 남아 빨간 오류 화면이 생길 수 있는 문제 예방 (각 선택창 고유 Key/초기값 재설정, 기존 저장값 보존)
- 전기 시공공종의 전력/제어케이블 **규격 선택** 제공. 없는 규격은 `직접입력`을 명시적으로 선택해서 등록. 과거 자유입력 규격은 변경 없이 복원.
- 카카오 위성지도는 Google Cloud Run을 거치지 않는 JavaScript SDK 직접 연결. 주소 검색 실패 시 시설명 검색 보조, 로딩 및 저장 대기 표시, 연결 새로고침, 가로 화면 레이아웃 대응.
- 기존 HWPX, 전기/건축/기계 데이터 저장키, 복명서/내역서 출력 기능은 그대로 유지.

## Windows 실행 (압축 완전히 풀기)
1. 이 ZIP 전체를 새 폴더에 풀고 `FieldOne_BUILD135` 폴더에 들어갑니다.
2. **`00_START_APK_BUILD.cmd`** 실행. Flutter 3.44.8 / Android SDK / JDK 사용.
3. 스크립트는 버전/필수 파일 검증 → `flutter pub get` → `flutter analyze --no-fatal-infos --no-fatal-warnings` → 전체 `flutter test` → `flutter build apk --debug` 수행.
4. 모든 단계 성공 시 `FieldOne_BUILD135_TEST.apk` 출력. 기존 앱과 패키지명이 달라 **별도 앱으로 설치**됩니다.
5. 실패하면 같은 폴더의 `BUILD135_TEST_BUILD_LOG.txt`와 `BUILD135_TEST_RESULT.txt` 두 파일을 보내 주세요.

## 기존 앱 덮어쓰기 (절대 서명키 새로 만들지 말 것)
원본 서명키 `android/fieldreport-shared.jks`, `android/key.properties` 가 있을 때만 `01_FINAL_UPDATE_APK_BUILD.cmd` 실행. 성공 시 `FieldOne_BUILD135_FINAL_SIGNED.apk` 생성. 기존 앱의 설치/데이터 유지 여부는 반드시 동일한 서명/패키지 ID에서 검증해야 합니다.

## 카카오 지도 초기 설정
1. https://developers.kakao.com 접속 → 앱 선택 → **카카오맵 사용 설정 ON**
2. [앱] → [플랫폼 키] → JavaScript 키 → **JavaScript SDK 도메인**에 `https://fieldon-survey.vercel.app` 추가
3. 카카오에서 무료 쿼터가 적용되는 앱인지 확인합니다. 무료 쿼터 앱이 아니면 결제가 필요할 수 있습니다.
4. 필드원 → 조사건 → 위성 위치도 → 첫 연결 시 **JavaScript 키** 입력, 저장.
5. 지도를 보면서 드래그/확대 → 타일 로딩 완료 → 위성도 저장·적용 → 조사 저장. 연결 오류 때 상단 새로고침. 실패하면 갤러리에서 직접 위치도 등록.
6. Google Cloud Run 결제/재가동/서비스 키는 필요하지 않습니다. 실기기에서 카카오 SDK 도메인·쿼터·화면캡처 동작은 별도 확인해야 합니다.

## 검증 상태
현재 패키지는 정적 점검 및 테스트 소스 추가 기준입니다. 이 환경에는 Flutter SDK와 서명키, 실기기가 없으므로 실제 Flutter 분석·전체 테스트·APK 컴파일·휴대전화 실행은 아직 **검증되지 않았습니다**. 이를 통과하지 않으면 `00_START_APK_BUILD.cmd`는 성공으로 표시하지 않습니다.

**주의:** 테스트 APK와 정식 APK는 서로 별개의 설치 패키지입니다. 운영 중인 앱을 삭제하거나 데이터를 초기화하지 마세요.
