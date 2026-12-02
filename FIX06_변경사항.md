# 필드원 BUILD120 FIX06 — AndroidManifest 병합 오류 해결

## 실제 FIX05 로그 오류

- `:app:processDebugMainManifest` 실패
- `application@label` 충돌: 메인 `필드원` vs 디버그 `필드원 검증`
- Java 17 인식 및 Flutter 174개 자동 테스트 통과, Gradle task `assembleDebug`까지 진행

## 변경 내용

- `android/app/src/debug/AndroidManifest.xml`의 `<application>`에 `tools:replace="android:label"` 추가
- `xmlns:tools="http://schemas.android.com/tools"` 선언
- 검증용 빌드 버튼 `06_BUILD_APK_ONLY_FIX06.bat` 추가 (전체 패키지와 PATCH 모두 포함)
- 전체 검증용 `01_FIELDONE_VERIFY_ON_NOTEBOOK.bat` 표시 이름만 FIX06으로 수정

## 안전성

- debug 패키지 ID: `com.example.field_report_mvp.notebooktest` (변경 없음)
- release 패키지 ID: `com.example.field_report_mvp` (변경 없음)
- 정식 앱 데이터, 기존 APK 및 서명키 변경 없음
- 원본 HWPX 7종 변경 없음

## 실행 방법

1. FIX06 전체 ZIP을 새 폴더에 압축 해제하거나 FIX05 폴더에 PATCH 압축 안의 상대경로 그대로 덮어쓰세요.
2. `06_BUILD_APK_ONLY_FIX06.bat` 실행
3. 성공하면 프로젝트 폴더에 `FieldOne_BUILD120_SAFE_TEST.apk` 생성
4. 실패하면 `verification_logs/FIX06_APK_BUILD.log`를 전송하세요.

**제한:** 이 환경에는 Windows Flutter/Android SDK가 없어 실제 Android APK 빌드를 수행하지 못했습니다. 설정 파일 문법, XML 파싱, ZIP 및 원본 보존 여부를 정적으로 검사했습니다.
