# 현장조사 통합 앱 0.9.6 BUILD120 — BUILD102~120 통합 개발본

기반: 사용자가 확인한 BUILD101 소스. BUILD102~120의 *기능 목표를 통합 소스에 한 번에 구현한 개발본*이며, BUILD102~119의 APK/ZIP을 각각 빌드했다는 의미가 아닙니다.

## BUILD별 반영 내용 (총 19단계)

| 목표 BUILD | 반영 위치 | 실제 기능 |
|---|---|---|
| 102 | `building_cost_input.dart` | 건축 자재의 시공단위당 자재 소비계수 필드 추가 |
| 103 | `building_cost_input.dart`, `building_cost.dart` | 자재 할증률 별도 저장·검증 및 실소요량 적용 |
| 104 | `building_cost.dart` | 자재단위당 가격 × 소비량으로 시공단위당 자재비 계산 |
| 105 | `building_cost.dart` | 시공면적(㎡)과 자재 실소요량(L·kg 등) 분리 |
| 106 | `building_cost.dart` | 직접 원/㎡ 단가와 소비량 방식 중복 청구 차단 |
| 107 | `building_cost.dart` | 미입력 할증률 자동 0% 처리 금지, 유효범위 0~100% 검사 |
| 108 | `building_cost.dart` | 출처 없는 자재단가 및 허용범위 밖 계수 미확정 처리 |
| 109 | `building_cost.dart` | 품목 규격/공법 변경 시 저장 근거 무효화 유지 |
| 110 | `building_excel.dart` | 건축 Excel `물량산출표`에 자재명·소비계수·할증·실소요량·단위·자재단가 열 추가 |
| 111 | `building_ui.dart` | 자재 소비량 방식 입력 및 실소요량 표시 연결 |
| 112 | `review_engine.dart` | 건축·전기 배전반·전기 설치공종 통합 잠정내역 감사 |
| 113 | `review_engine.dart` | 미확정 행별 검토 사유 / 시설ID 요약 |
| 114 | `review_engine.dart` | 전기 기초 실측은 유효성만 검사하고 이중 금액 합산 제외 |
| 115 | `review_ui.dart` | 프로젝트별 네 분야 검토 현황/잠정 부분합계 표시 |
| 116 | `review_engine.dart`, `review_ui.dart` | 동일 건축 위치·공종 중복 경고, 분야·문자열 검색 |
| 117 | `project_backup.dart`, `review_ui.dart` | 프로젝트별 건축/전기 4개 저장소 JSON 로컬 백업, ID 검사 |
| 118 | `review_engine.dart`, `review_ui.dart` | 검토목록 UTF-8 BOM CSV 내보내기, CSV 수식 인젝션 이스케이프 |
| 119 | `review_ui.dart`, `project_backup.dart` | 백업 무결성 검사 및 복원 전 안전 스냅샷·오류 시 롤백 |
| 120 | `test/build120_*`, `VERIFY_BUILD120_ON_PC.bat` | 통합 회귀테스트 코드 19개와 PC 검증 스크립트, 버전 갱신 |

## 사용자 화면

기존 사업 상세 화면 → **통합 검토센터 · 백업(BUILD120)**:
- 건축 보수, 배전반, 전기 설치, 전기 기초조사의 건수와 검토 사항 표시
- 전체 금액은 *입력 출처 기준의 잠정 부분합계*로 표시(승인된 설계 총공사비 아님)
- 로컬 백업/복원 버튼, 외부 저장 가능한 JSON 백업 및 검토목록 CSV 버튼
- **백업은 건축/전기 확장데이터 4개 저장소만 포함**; 기계 프로젝트, 사진, HWPX, 메인 내역서는 제외함
- 외부 JSON 파일을 앱으로 다시 가져오는 파일선택 UI는 **이번 버전에서 미구현**(내부 저장한 스냅샷 복원만 지원)
- 복원/내보내기 저장이 사용자에 의해 취소되면 실제 외부 파일이 생성되지 않을 수 있음

건축 보수 조사 → 조사 추가 → 해당 조사 **재료 단가** 설정:
- 기존 방식 A: 자재·보수공사 직접단가(원/㎡, 원/m, 원/개소 등)
- 선택 방식 B: `자재 소비계수(자재단위/시공단위)` × `1+자재할증률(%)` × `자재단가(원/자재단위)`.
- A·B 동시 입력 금지. 0% 할증은 출처를 확인해 명시적으로 입력해야 함. 자동 계수/할증을 내장하지 않음.
- 현재 1개 건축 조사항목의 `material` 단계에 **대표 자재 한 종류**의 상세 소비 산식을 연결. 다종 자재 복합 일위대가와 공법별 제조사 소비량 자동매칭은 미구현.
- 산출 예: 우레탄 방수 시공 36㎡ × 1.5L/㎡ × 1.10 = 59.4L. 자재 8,000원/L를 검토 입력하면 잠정 자재비 475,200원. 모두 시험 입력값이며 실제 적용 근거가 아님.

## 검증 수준 및 제한

- 정적 파일 SHA 보존, 괄호 검사, 모듈 및 화면 연결, HWPX ZIP 무결성 검사: `STATIC_VALIDATION_BUILD120.txt` 참조.
- `test/build120_material_basis_test.dart` 11개, `test/build120_review_backup_test.dart` 8개, 총 **19개 신규 테스트 코드 작성**. Flutter SDK 부재로 실행은 하지 않음.
- 2026년 한국농어촌공사 품셈·노임·제경비율·VAT 자동 확정은 구현하지 않음. 근거 없는 단가는 계속 검토 필요.
- **Flutter analyze/test, APK 빌드, 한컴독스/한글 HWPX 및 PC Excel 테스트 미완료.**
- `VERIFY_BUILD120_ON_PC.bat`는 Windows PC에서 Flutter가 PATH에 있는 경우에만 실행 가능. `pub get → analyze → test → debug APK` 순서로 실패 시 중단.

## 변경 파일 및 보존

신규: `lib/review/` 3개, `test/build120_*.dart` 2개, `VERIFY_BUILD120_ON_PC.bat`, `README_BUILD120...`.
수정: `building_cost_input.dart`, `building_cost.dart`, `building_excel.dart`, `building_ui.dart`, `lib/main.dart`, `pubspec.yaml`.
보존: 기존 기계 계산/복명서 출력 코드, 기존 전기 계산 코드, HWPX 원본 7개, 기존 건축 데이터 저장 스키마 1 및 읽기 호환.

## 주의

이 개발 ZIP은 앱이 PC에서 실제 정상 빌드된 APK라는 뜻이 아닙니다. **실사용 배포 전 반드시 PC 테스트와 업무용 원본 서식 비교 검증이 필요합니다.**
