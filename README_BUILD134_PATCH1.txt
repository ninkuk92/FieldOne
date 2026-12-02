# FieldOne BUILD134 – Windows APK 제작 전 버전검사 오류 수정판 (Patch 1)

## 왜 다시 수정했나요?
사용자께서 보낸 BUILD134 로그에는 `Unexpected app version. Expected 0.9.6+134.` 가 표시됐습니다.
소스 `pubspec.yaml`은 이미 `version: 0.9.6+134`인데, `BUILD134_APK_BUILDER.ps1`이 잘못된 이전 버전 `0.9.6+133`을 찾고 있어 APK 빌드 실행 전에 실패했습니다.
이번 파일에서는 검사식을 실제 버전과 일치시켰고, 불일치하면 실제 설정된 버전이 무엇인지 로그에 적도록 개선했습니다.

## 노트북에서 실행
1. 반드시 이 ZIP을 *새 폴더*에 전체 압축 해제합니다. 기존 BUILD134 폴더와 섞거나 덮어쓰지 마세요.
2. `FieldOne_BUILD134` 폴더에서 `00_START_APK_BUILD.cmd` 더블클릭합니다.
3. Flutter 분석 → 전체 테스트 → `flutter build apk --debug` 순서로 진행됩니다.
4. 성공 시 같은 폴더에 `FieldOne_BUILD134_TEST.apk`, `BUILD134_TEST_RESULT.txt`가 생성됩니다.
5. 실패 시 `BUILD134_TEST_RESULT.txt`, `BUILD134_TEST_BUILD_LOG.txt`를 첨부해 주세요.

## 중요한 안전사항
- TEST APK는 `com.example.field_report_mvp.notebooktest`이므로 기존 설치 앱과 별개입니다.
- `01_FINAL_UPDATE_APK_BUILD.cmd`는 기존 앱의 **원본** 서명키가 있어야만 작동합니다. 기존 앱을 삭제하지 마세요.
- 카카오맵 설정/위성지도 저장 기능은 실제 휴대전화에서 별도로 확인해야 합니다.
- **이번 검증은 ZIP/버전검사 일치/소스검사이며 Flutter 전체 테스트 및 APK 생성 성공은 아직 확인하지 못했습니다.**
