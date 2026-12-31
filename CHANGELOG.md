# BUILD149 후보

- 분야별 문서 동선 통일, 건축 내역 편집 진입 및 복귀 갱신, 생성 파일 보관·재열기.
- Flutter 웹 빌드와 브라우저 저장 어댑터 추가. 업데이트 서명·릴리스 검증 및 사진 복구 보강.
- 상세 검증과 실기기 미확인 항목: FIELDONE_BUILD149_REVIEW.md.

## 2026-12-31: 문서·전기·건축 UX 통합 후보 (미배포)
- 기계·전기·건축의 복명서/HWPX 및 내역/Excel 작업 동선을 통일하고, 열기·공유·다른 위치 저장을 제공합니다.
- 전기 배전반·시공 내역 통합 탭과 전체 목록, 조사 연결·수동 대조 안내를 추가했습니다.
- 건축 입력칸 간격을 정리하고, 일부 조사 복명서에 다른 위치도가 섞이지 않도록 했습니다.
- 기계 내역 변경 확인, 견적자재 금액과 Excel 연결, 기존 의견 보존을 개선했습니다.

## BUILD148 기반 PR #8 후보: 전기 조사 연결 검토 (미배포)
- 동일 규격이라도 조사 ID가 다르면 별도 물량으로 연결하며 중복 후보는 확인합니다.
- 기존 연결과 조사값이 다르면 표시하고, 표준행 누락과 미확정 단가를 구분합니다.
- 산출 기준 변경 전 이력을 보존하고 추가 비용은 재확인 전 합산하지 않습니다. 미지정 번호는 내부 ID 대신 ‘미지정’으로 출력합니다.
- 전기 시공내역 스키마 2는 이전 자료를 읽고, 구버전의 새 자료 덮어쓰기를 차단합니다. 기계 원본 양식 및 데이터 키 유지. 실제 기기·서명 APK 검증 전입니다.

## BUILD148 기반 UX 개선 후보 (미배포)
- 전기 조사 목록 우선, 신규 조사 및 기존 조사에 설비 추가, 입력 화면 분리, 삭제/취소 확인.
- 건축 기존 조사에 보수공종 추가, 조사번호 자동 제안, 내역/단가 검토 접기.
- 저장 스키마·산출식·기계 양식 불변. CI 및 APK 미검증.

## BUILD147 (0.9.6+147)
- `lib/main.dart`, `lib/review/review_ui.dart`에 `dart:typed_data` import 복원(`Uint8List` 컴파일 오류 25건 해소) 및 미사용 private 함수 3건 제거.
- `flutter analyze` 경고 18건(`unnecessary_null_comparison`, `invalid_null_aware_operator`, `dead_code`) 및 정보 39건(`curly_braces_in_flow_control_structures`, `dangling_library_doc_comments`, `use_super_parameters`, `unnecessary_brace_in_string_interps`, `unnecessary_underscores`, `prefer_interpolation_to_compose_strings`, `avoid_relative_lib_imports`) 전수 수정 → **0 issues**.
- BUILD147 버전 동기화 (`pubspec.yaml`, `lib/main.dart`, `BUILD147_APK_BUILDER.ps1`, `.cmd`, `VALIDATE_SOURCE_6_PASSES.py`).
- GitHub Actions CI (`47023538808`: 204 tests passed) 및 수동 테스트 APK 빌드 (`47025897616`: universal debug APK) 완료.
- 전기·건축 HWPX R02 출력 샘플 및 Excel 10시트 LibreOffice Calc 수식·금액 교차 검증 완료.
- 기계 HWPX/Excel 원본 양식, 기존 기능, 단가 원본, 업데이트 보안 정책 변경 없음.

## BUILD145 (0.9.6+145)
- PR/main 검증과 수동 테스트 APK 생성 분리, AI 브랜치 push/PR 중복 실행 제거.
- Flutter/pub/Gradle 캐시, ABI 선택, 아티팩트 14일 보관, 실행 요약.
- 정식 배포 검증/서명/승인 유지. 기존 업무 및 업데이트 기능 변경 없음.

# 변경 이력

## BUILD144 — 앱 내부 정식 업데이트 후보
- 첫 화면 업데이트 카드, 실행·재개·1시간 간격 확인, 신규 버전 안내 및 변경사항.
- APK 크기·SHA-256 검증, 진행률, 최대 3회 재시도, 승인된 GitHub 다운로드 경로 제한.
- 설치 전 기계·전기·건축·위치도 등 저장 설정과 앱 내부 사진/문서 ZIP 백업, CRC 확인, 최근 3개 보관 및 내보내기.
- Android 원본 패키지/버전/서명 검사 및 사용자 설치 승인. 디버그 APK는 기존 데이터와 분리.
- 승인된 main에서 CI 통과 후 원본 서명 정식 APK를 생성하고 별도 GitHub Releases에 등록하는 워크플로 추가.
- Flutter/Android 실제 빌드·기기 검증 및 공개 배포는 미실행.

## BUILD143 — 공동 개발 검증 후보
- 건축 보고서가 선택 조사만 표시하도록 subset 적용, 조사 그룹 getter의 미선언 변수 제거.
- 업데이트 안내의 단일 인용 문자열 실제 줄바꿈을 이스케이프 처리하고 앱 표시 버전 동기화.
- Windows 빌더 및 CMD 버전 143 통일, lockfile 강제, 기존 테스트 버튼명 동기화.
- 공동 AI 규칙, 인수인계, 이슈, PR 체크리스트, 정적 CI 사전검증, GitHub 업로드용 wrapper 추적 및 서명자료 무시 규칙 보강.
- 정식 배포 미승인. Flutter 컴파일 및 실기기 검증 미실행.

## BUILD142
- 원본 변경 내역: `BUILD142_CHANGES.md` 참조.

## BUILD141 이전
- 원본 README 및 버전별 기록 참조. 역사 기록의 버전은 변경하지 않음.

## 0.9.6+146
- 전기·건축 HWPX 기존 기계 R02 출력기 연동 및 이메일 첨부.
- 전기·건축 내역 기계 Excel 생성기로 통합, 총괄표 직접비 연결과 재계산 요청.
- 전기 설비 분류/세부 공종 및 조사 항목 내역 연결. 기존 저장자료 유지.
