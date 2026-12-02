# FieldOne BUILD134 — 카카오맵 직접 연결 (Cloud Run 사용 중단)

## 변경 내용
- 주소→좌표 검색을 기존 유료 Cloud Run이 아닌 Kakao Maps JavaScript SDK의 `services.Geocoder.addressSearch`로 처리
- 위성+지명(HYBRID) / 순수 위성(SKYVIEW) 지도, 드래그·줌 지원
- 지도 화면에서 `위성도 저장·적용` 선택 시 Android PixelCopy로 **사용자가 현재 보고 있는 화면 한 장**을 캡처해 기존 PhotoStorage에 등록
- 기계·전기·건축·준설 조사에 연결된 위치도 원본 데이터 형식은 유지
- 기존 갤러리 직접등록 기능 유지. Android PixelCopy 실패·지도 API 장애 시 휴대전화 기본 스크린샷을 찍고 갤러리에서 위치도를 등록
- 카카오 JavaScript 키는 사용자가 앱 내 설정에서 최초 1회 입력, APK·ZIP에 키 미포함

## 설정 절차
1. https://developers.kakao.com 에서 기존 카카오 앱 선택
2. **카카오맵 > 사용 설정 > ON** 및 해당 앱에 **카카오맵 무료 쿼터** 뱃지가 있는지 확인. 2026.7.21 이후 첫 활성화 앱만 무료 쿼터 대상이 될 수 있음.
3. 앱 > 플랫폼 키 > JavaScript 키 > **JavaScript SDK 도메인**에 `https://fieldon-survey.vercel.app` 등록.
4. 필드원 > 조사건 > 지도 서비스 > 주소로 위성 위치도 만들기 > JavaScript 키 입력. 다른 키 유형(REST/Admin) 금지.
5. 주소 검색 후 지도 이동·확대 → 위성도 저장·적용 → 조사 저장 → 복명서 출력 확인.
6. 지도 저장이 안 되면 **갤러리에서 위치도 등록**으로 직접 등록.

## 중요 제한사항
- Google Cloud Run 서버는 더 이상 지도 호출에 사용하지 않음. 설정된 웹뷰 baseUrl은 기존 `fieldon-survey.vercel.app`로, 카카오 SDK 도메인 인증을 위해 사용하며 별도의 유료 서버는 필요 없음.
- 웹뷰가 메모리에서 생성한 HTML을 등록 도메인의 baseUrl로 실행하는 방식은 모바일 실기기에서 최종 확인이 필요함. 도메인 정책이 달라져 동작하지 않는 경우 정적 HTML 페이지를 실제 Vercel에 배포하는 방식으로 전환해야 함.
- PixelCopy가 Android WebView를 바르게 포함하는지 실기기 검증 필요. 캡처는 사용자가 보는 화면 한 장만 대상으로 하며 원본 지도 타일을 직접 수집하거나 이어 붙이지 않음. 카카오 저작권 로고와 출처를 가리지 말 것.
- 카카오맵 무료 쿼터 대상이 아니거나 소진된 경우 무료 이용이 불가할 수 있으며, 카카오 앱 사용 설정과 쿼터를 먼저 확인해야 함.
- 기존 앱 업데이트 배포 시 **같은 서명키**가 있어야 기존 앱의 데이터 보존 가능.
- 현 실행환경에는 Flutter/Android SDK가 없어서 flutter analyze / flutter test / APK 실기기 구동은 아직 검증 불가.
