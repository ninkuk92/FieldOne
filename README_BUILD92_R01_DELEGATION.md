# BUILD92 — 부장 전결 여부 선택

BUILD91 코드 기반. 기존 7개 HWPX에는 두 번째 결재칸 아래 `전결` 표시가 이미 존재합니다.

- 출장 기본정보 > R01 결재 설정 > **부장 전결** ON/OFF
- ON(기본): 두 번째 결재자(기본 부장) 하단 셀에 `전결` 표시
- OFF: 해당 셀을 빈칸으로 출력 (일반 결재)
- 결재 직책 3개 자유 변경 및 협조자 선택 기능 그대로 유지
- 프로젝트 JSON 저장 키 `approvalRole2Delegated`; 기존 프로젝트 기본값 true
- 결재 표의 열·행 수, 경계선, 나머지 결재칸 등 원형 보존
- 테스트: test/r01_approval_settings_test.dart 기본값, JSON roundtrip, 구버전 호환 확인용 업데이트
- 정적 HWPX XML·ZIP 검증을 별도 수행하고 실제 Flutter 및 한글 출력 검증 필요

원본 BUILD91 프로젝트는 변경하지 않고 새 BUILD92 소스를 제공합니다.
