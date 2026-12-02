# FieldOne BUILD121 FIX09 — 전기 조사 화면 컴파일 오류 수정

## 오류 및 수정

- 기존 오류: `lib/electrical/electrical_ui.dart:274:29` — `Wrap`에 없는 `mainAxisSize` 매개변수 사용.
- 변경: `trailing: Wrap(mainAxisSize:MainAxisSize.min, children:...)` → `trailing: Row(mainAxisSize:MainAxisSize.min, children:...)`.
- 효과: 목록의 수정/삭제 아이콘을 가로로 배치하면서 유효한 Flutter 위젯 매개변수만 사용합니다.
- 사용자 조사자료, 데이터 모델, 단가 산출, HWPX 원본 7종, 디버그 applicationId 및 서명 설정은 변경하지 않습니다.

## 빌드 방법 (Windows)

1. FIX08에서 **간편 패치**를 적용할 경우, 프로젝트 최상위 폴더에 압축 해제하고 덮어쓰기 확인.
2. `10_BUILD_APK_ONLY_FIX09.bat` 실행.
3. 성공하면 프로젝트 최상위 폴더에 `FieldOne_BUILD121_FIX09_DEBUG.apk` 생성.
4. 실패 시 `verification_logs\FIX09_ANALYZE.log` 또는 `FIX09_APK_BUILD.log` 업로드.

**검증 수준**: 해당 Flutter API 호출 오류의 소스 수정을 정적으로 확인하고 ZIP 무결성을 검사했습니다. 현재 실행 환경에는 Flutter SDK가 없으므로 실제 컴파일·APK 빌드 성공까지 검증하지 않았습니다.
