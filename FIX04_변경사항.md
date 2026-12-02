# 필드원 BUILD120 FIX04 — Java 25 / Gradle 호환성 개선

## 실제 노트북 로그에서 확인한 사실
- Flutter 3.44.8, 의존성 설치, 정적 분석 성공(경고/정보 82건 존재).
- `flutter test` **174개 모두 통과**.
- APK 생성 시 `Gradle task assembleDebug`가 **`25.0.2`** 메시지와 함께 실패.
- 사용자의 Flutter가 지정한 Android Studio JBR은 **Java 25.0.2**.
- 앱의 Gradle Wrapper는 **8.14.1**이며, 이 버전의 실행 JVM으로 Java 25는 지원하지 않음.

## FIX04 수정
1. `tools/FieldOne_Verify.ps1`: JDK 21 또는 17 자동 검색. JDK 21 우선.
2. 발견된 JDK를 `JAVA_HOME` 및 `flutter config --jdk-dir`로 지정한 후 Android 도구 확인 및 APK 빌드.
3. JDK 17·21 모두 없으면 불명확한 Gradle 오류를 내지 않고 설치 경로와 이유를 표시.
4. `04_INSTALL_JDK21_IF_NEEDED.bat`: 사용자가 동의할 때만 `winget`으로 Eclipse Temurin 21 설치.
5. **검증 APK 고유 패키지** `com.example.field_report_mvp.notebooktest`, 기본 Android 디버그키를 유지. 원래 설치 앱/데이터 무변경.

## 다시 실행 방법
1. 완전히 새 폴더에 FIX04 ZIP 압축 해제.
2. `01_FIELDONE_VERIFY_ON_NOTEBOOK.bat` 실행.
3. JDK를 찾지 못하면 `04_INSTALL_JDK21_IF_NEEDED.bat` 실행 후 1번 다시 실행.
4. 성공하면 `FieldOne_BUILD120_SAFE_TEST.apk` 파일 확인.
5. 실패하면 `verification_logs` 폴더의 최신 로그 첨부.

## 추가 주의
- `flutter config --jdk-dir`은 **사용자 PC의 Flutter 설정을 변경**하며, 이후 프로젝트에도 Java 21 또는 17을 사용하게 됩니다. 앱 자체나 저장자료, 기존 서명키는 변경하지 않습니다.
- Android 라이선스 미승인은 별도 문제입니다. 필요하면 `03_ANDROID_LICENSES_IF_NEEDED.bat` 실행 후 다시 시도합니다.
- 이 패키지에서는 Windows 실기기 Flutter 빌드를 실행하지 않았습니다. 코드/압축 구조 검사는 수행했지만 APK 빌드 성공 여부는 새 로그로 확인해야 합니다.
