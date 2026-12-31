# BUILD149 후보: 화면·문서·웹 교차검토

기준: PR #8의 e604a736784e9661232205bc83001ac79c1f5c8f. 이 문서는 후보 변경과 검증 범위를 기록합니다. 정식 서명 APK 또는 main 병합을 의미하지 않습니다.

## 변경 내용
- 기계·전기·건축의 화면 동선을 '복명서·이메일 / 내역서·Excel / 생성 파일'로 통일했습니다. 건축은 조사 0건이어도 내역서 진입이 보이고, 내역 편집은 별도 화면에서 진행합니다.
- 생성 시점의 HWPX/XLSX 바이트를 보관합니다. 프로젝트·분야별 목록과 전체 목록을 구분하며, 이전 파일은 출처를 알 수 없으면 전체 목록에서만 표시합니다. 기존 양식과 저장 키는 바꾸지 않았습니다.
- Flutter Web을 추가했습니다. 웹 문서와 사진은 브라우저 IndexedDB, 조사자료는 브라우저 저장소를 사용합니다. Android 앱과 동기화되지 않습니다. 브라우저 데이터를 지우면 자료를 잃을 수 있습니다. 웹 문서 공유·다운로드는 파일을 먼저 읽은 뒤 새 버튼 탭으로 실행합니다.
- Android 업데이트는 기존의 사용자 설치 승인과 패키지·버전·서명·해시 검증을 유지합니다. 릴리스 스크립트는 draft URL과 공개 URL을 구분하고 APK, latest.json, 릴리스 본문이 모두 일치할 때만 게시합니다.

## 교차검토 기록
같은 소스 발췌와 후보 diff를 Gemini 및 Claude에 수동 전달했습니다. 실시간 AI 간 연결이나 실제 기기 실행을 뜻하지 않습니다. GPT는 코드와 테스트 결과를 다시 대조했습니다.

| 검토 | 근거와 조치 | 남은 확인 |
|---|---|---|
| Gemini | 건축 진입/로드, 문서 보관, Android 서명·버전, 분야 필터 및 웹 업데이트 버튼을 지적했습니다. 분야 필터와 웹 버튼을 수정했습니다. 기존 Excel 구조 검증은 _applyA4Landscape에 존재함을 확인했고, 보관 시 실제 바이트도 비교합니다. | Safari 공유·다운로드, 실제 iPhone 키보드·저장소 |
| Claude Opus 5.6 | draft URL 재시도, 사진 오귀속, 건축 단가 합계·단위 문제를 지적했습니다. 후보 재검토에서 웹 난수 상한, 건축 복귀 후 오래된 저장 기준, APK 서명 플래그, 복구 사진 취소, 동일 이름 첨부 캐시와 draft 본문을 추가 지적했습니다. 해당 경로를 수정했습니다. | 구형 Android 서명 실기기, 실제 GitHub draft 배포 |
| GPT | 저장 키와 원본 양식 유지, 충돌 시 덮어쓰기 차단, 샘플 문서·사진 보관·재열기, 업데이트 메타데이터 검사를 코드와 자동화 테스트로 대조합니다. | 서명 APK 설치·기존 자료·한글/Excel 실기기 확인 |

## 검증 절차
1. `flutter pub get --enforce-lockfile`
2. `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings`
3. `flutter test --no-pub`
4. `flutter test --platform chrome --no-pub test/web_storage_browser_test.dart`
5. `python3 VALIDATE_SOURCE_6_PASSES.py`, `python3 scripts/check_collaboration.py`, `python3 scripts/check_update.py`, `python3 scripts/check_ci.py`, `python3 -m unittest discover -s scripts -p test_publish_release.py`
6. `flutter build web --release --no-pub --no-wasm-dry-run`. PR의 FieldOne web preview 작업에서 웹 빌드 묶음을 내려받을 수 있습니다. 로컬에서는 웹 서버로 열고, index.html을 파일로 직접 열지 않습니다.

## 로컬 실행 결과
- Flutter 3.44.8 분석: 이슈 0건. VM 테스트 252개 통과. 정적 검사 4종과 릴리스 모의 테스트 3개 통과.
- Flutter Web 릴리스 빌드 성공. 비공개 웹 미리보기에서 가상 건축 균열 3m를 입력해 내역서 미리보기, XLSX 생성, 생성 파일 목록에서 재열기를 확인했습니다. 실제 iPhone Safari는 미확인입니다.
- PR #8의 a8a3256에서 [FieldOne CI](https://github.com/ninkuk92/FieldOne/actions/runs/52874828030)와 [웹 CI](https://github.com/ninkuk92/FieldOne/actions/runs/52874828120)가 성공했습니다. 웹 CI에는 Chrome 저장·재열기 시험이 포함됩니다. 로컬 Chrome 자동 시험은 샌드박스 소켓 제한으로 실행하지 못했습니다.
- 실제 웹 화면에서 건축 자료가 있는데 홈에 기계 기준 0건으로 보이는 문제를 발견했습니다. 홈의 기계·전기·건축 조사 건수를 따로 표시하도록 보완했습니다.
- 릴리스 스크립트 테스트의 게시 메시지는 가짜 gh를 사용한 모의 결과이며 실제 릴리스 게시가 아닙니다.

## 수동 수락 기준
- 건축 조사 0건에서 내역서 진입 → 새 조사/단가 입력 → 복귀 → 다시 저장. 두 화면 동시 수정 시 기존 자료 덮어쓰기 금지.
- 합성 조사로 HWPX/XLSX 생성 → 원본 열기/공유 → 조사 수정 → 앱 재시작 후 이전 파일의 바이트 동일성 확인.
- Android 이전 정식 서명판에서 다음 정식 서명판으로 업데이트하고 사진·조사·내역 보존 확인. 테스트 APK는 정식판에 덮어쓸 수 없습니다.
- iPhone Safari에서 사진 추가, 파일 저장·공유, 재접속 후 유지, 키보드와 화면 가림을 확인합니다. 브라우저 저장은 영구 백업이나 기기간 동기화가 아닙니다.
- 실제 현장 원본·인증키는 공개 저장소에 올리지 않습니다. 테스트 자료만 사용합니다.
