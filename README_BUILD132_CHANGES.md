# FieldOne BUILD132 변경사항

- 기존 출장복명서(HWPX) 원본을 임시 폴더 대신 `getApplicationDocumentsDirectory()/generated_hwpx`에 보관하여 재전송 버튼이 장시간 이후에도 작동하도록 변경.
- 프로젝트 화면의 '이메일 보내기 (저장된 복명서·Excel)'에서 보유한 두 파일을 한 번에 첨부. 파일이 없으면 먼저 생성 안내. 선택창을 여는 것이며 실제 발송 완료를 앱이 확인할 수는 없습니다.
- Android FileProvider + ACTION_SEND / ACTION_SEND_MULTIPLE로 첨부파일 URI 권한 부여 및 앱 선택창 구현. 네이티브 경로 실패 시 share_plus 공유창 시도. 메일 앱의 계정 설정 필요.
- 밸브 교체범위 3가지(액추에이터 / 본체 / 전체)를 JSON으로 저장. 부분교체는 단가 오적용 방지를 위해 자재 및 시공 별도 견적 항목으로 남김. 전체교체는 기존 자동 산출경로 유지.
- 표지 상단 행정 표기, 군/시/구 추출. CI 마크를 하단 별도 행으로 이동.
- 공사개요, 총괄표 요율 연계 비고, 순공사비, 일위대가, 물량산출표 표시 수정을 코드에서 적용. 서식 검증은 Windows에서 생성한 XLSX로 추가 확인 필요.
- 지도 서버 URL/서비스 접근은 이 소스의 지도 진단 버튼에서 검사할 수 있지만, Cloud Run/Kakao 키의 복구는 계정 권한이 있어야 진행 가능.

검증 주의: Flutter SDK/Android SDK가 이 파일을 만든 실행 환경에는 없어 APK 실빌드 및 실기기 메일/지도 연결은 미검증입니다.

## 위치도 복구 상세

1. [필드원] 프로젝트의 **지도 서비스·위치도** → 우측 `?` 아이콘 → 연결 방법을 확인합니다.
2. `https://field-report-map-server-25435395153.asia-northeast3.run.app/health` 를 기기 브라우저에서 확인합니다. HTTP 200이라도 카카오 지도 렌더링 성공을 보장하지 않습니다.
3. Google Cloud Run에서 `field-report-map-server` 서비스가 배포됐는지, 인증 설정과 요청 로그를 확인합니다. 외부 공개여부는 기관 보안정책 검토 후 판단하세요.
4. Kakao Developers 앱 → 플랫폼 키 → JavaScript 키 → JavaScript SDK 도메인에서 **현재 지도 웹서버의 출처(origin)**를 허용했는지 확인합니다. 클라이언트에 서버 비밀키를 직접 넣지 마세요.
5. 복구 전에는 갤러리에서 지도 이미지를 선택해 조사건에 등록할 수 있습니다.
