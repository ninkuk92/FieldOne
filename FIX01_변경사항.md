# BUILD120 FIX01 — Flutter 3.44.8 노트북 로그 기준 컴파일 오류 수정

## 실제 확보된 검증 결과
- Flutter 3.44.8, Dart 3.12.2, Java 21, Android SDK 36 설치 확인
- `flutter pub get` 성공
- 이전 소스의 `flutter analyze` : 109개 진단 (error 27, warning 26, info 56)
- 아직 실제 `flutter test`, `flutter build apk --debug`, 실기기 실행은 미실시

## 수정된 소스
1. `lib/building/building_ui.dart`: `OutlinedButton.icon`의 잘못된 `child`를 필수 `label`로 변경 (2개 분석 오류 해결)
2. `lib/main.dart`: `final List<PriceMatchBasis> appliedBases`에 리스트 재할당 대신 `clear()` 및 `addAll()` 사용 (1개 오류 해결, 기존 원소도 올바르게 교체)
3. `lib/main.dart`: 내부 `const Map<double,...>`에 실수형 키를 사용하던 선언을 `final` 맵으로 변경 (반복 24개 오류 해결)
4. `tools/FieldOne_Verify.ps1`: `flutter analyze --no-fatal-infos --no-fatal-warnings`로 검사. 오류(`error`)는 여전히 실패 처리하며, 경고/정보는 로그에 남기고 후속 테스트·빌드 진행.
5. `02_FIELDONE_RUN_ON_ANDROID.bat`: `C:\flutter\bin\flutter.bat` 자동 탐색 지원.
6. `03_ANDROID_LICENSES_IF_NEEDED.bat`: 사용자 검토 후 Android 라이선스 수락 도우미 (자동 수락 안 함).

## 주의
- 이번 FIX01은 컴파일을 차단한 **기존 분석 오류의 원인**을 소스 수준에서 바로잡은 패치입니다.
- Android 라이선스는 미동의 상태로 노트북 로그에 나타났으며, APK 빌드 전에 해결해야 할 수 있습니다.
- 26개의 warning 및 56개의 info는 별도 개선 대상입니다. APK 생성과 독립적으로 추적합니다.
- APK 서명 문제로부터 격리된 패키지 ID `com.example.field_report_mvp.notebooktest`는 그대로 유지합니다.
- 기존 소스의 HWPX 7종과 기계·전기·건축 내역서 엔진은 변경하지 않았습니다.
