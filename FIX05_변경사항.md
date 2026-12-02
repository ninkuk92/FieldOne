# 필드원 BUILD120 FIX05 — Android Gradle Kotlin DSL 오류 수정

## 이번 실제 로그에서 확인된 문제

- FIX04에서 Flutter 분석(컴파일 오류 0건)과 자동 테스트 174개 통과.
- Gradle 실행 환경 JDK 17.0.20 정상 전환.
- **APK 빌드 중** `android/app/build.gradle.kts:10:30 Unresolved reference: util` 오류 발생.
- `kotlinOptions.jvmTarget` 구식 DSL도 오류로 보고.

## 수정

- `android/app/build.gradle.kts` 상단에 `import java.util.Properties`, `import org.jetbrains.kotlin.gradle.dsl.JvmTarget` 추가.
- `java.util.Properties()`를 `Properties()`로 변경.
- `kotlinOptions { jvmTarget = ... }`를 `kotlin { compilerOptions { jvmTarget.set(JvmTarget.JVM_17) } }`로 교체.
- 기존 앱 applicationId 및 release 서명 요구 유지, debug `applicationIdSuffix = ".notebooktest"` 유지.
- 기존 기계/전기/건축 코드, HWPX 양식 변경 없음.

## 실행 방법

1. 이 ZIP을 **새 폴더**에 완전히 압축 해제.
2. 시간이 급하다면 `05_BUILD_APK_ONLY_FIX05.bat` 실행 (기존 FIX04에서 검증을 마쳤고 Flutter에 Java 17이 지정됐을 때 추천).
3. 전체 검증을 다시 하려면 `01_FIELDONE_VERIFY_ON_NOTEBOOK.bat` 실행.
4. 빌드가 또 실패하면 `verification_logs/FIX05_APK_BUILD.log` 또는 전체 로그를 보내주세요.

> **중요:** 이 세션에서는 Windows Flutter/Android 빌드를 실행할 수 없으므로 APK 성공을 보장하지 않습니다. 수정한 내용은 로그에서 확인된 Gradle DSL 오류를 해결하기 위한 것입니다.
> 휴대폰 기존 앱을 삭제하거나 release 서명키를 바꾸지 마세요.
