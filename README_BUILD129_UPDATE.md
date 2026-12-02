# FieldOne BUILD129: 인터넷 버전 확인 + APK 다운로드 폴백

## 구현 범위
- 실행 시 공식 HTTPS 서버의 `/fieldone-updates/latest.json`을 확인합니다. 통신 오류가 나도 오프라인 현장조사를 중단하지 않습니다.
- 프로젝트 목록 우측 상단 아이콘으로 수동 확인할 수 있습니다. 목록 하단에는 **APK 받기** 버튼을 상시 표시합니다.
- 서버에 현재 앱의 Android `versionCode`보다 높은 배포가 등록되어 있을 때만 대화상자를 표시하고, 공식 호스트의 APK 주소를 브라우저로 엽니다.
- 실제 설치는 Android 시스템이 처리합니다. **무단 설치/자동 삭제/자료 삭제 기능 없음**.
- `lib/update/fieldone_update_service.dart`, `test/update_service_test.dart`, `MainActivity.kt`의 `getAppVersion`에 구현되어 있습니다.

## 실제 배포에 필요한 작업
1. 이전 운영 APK와 동일한 Android `applicationId` 및 원본 **release signing key**를 확보합니다. BUILD88 이후 테스트 APK는 `.notebooktest`로 **기존 운영 앱을 업데이트할 수 없습니다.**
2. PC에서 `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --release`를 통과시킵니다. 운영 APK는 원본 서명키로만 빌드해야 합니다.
3. `fieldone_updates_deploy/fieldone-updates/`의 `index.html`, `latest.json` 및 실제 서명된 APK를 기존 Vercel 사이트의 `public/fieldone-updates/`에 배포합니다. 기존 Vercel 배포 권한이 필요하며 현재 배포된 것은 아닙니다.
4. APK의 실제 빌드번호와 `latest.json`의 `versionCode`를 동일하게 설정하고 `apkUrl`을 실제 APK HTTPS 주소로 입력합니다. APK URL 다운로드 확인을 끝낸 뒤에만 `"enabled": true`로 변경합니다.
5. 원본 설치 앱에서 업데이트 설치 시험(기존 사진·현장자료·백업 확인), 인터넷 미연결 시험, HTTPS 연결 장애 시험, 누락된 APK 파일에 대한 시험을 진행합니다.

## 주의
- 현재 템플릿은 `enabled:false`이며 실제 APK 파일을 포함하지 않으므로 다운로드/설치 배포는 활성화되어 있지 않습니다.
- 코드 내 공개 버전은 `0.9.6+129`이며 Vercel에 다음 릴리스를 올릴 때에는 설치 대상보다 큰 build number를 사용하세요.
- 자동화된 것은 **새 버전 확인 및 알림**입니다. APK 다운로드 후 설치 승인 절차는 Android 보안 정책상 사용자가 진행합니다.
- 파일 자체를 암호화·보안검증하는 서비스는 포함되어 있지 않으므로 서버 접근권한을 제한하고, APK SHA256·서명 증명서 지문을 별도로 검증하는 운영 절차를 권고합니다.
- 출장자료 서버 자동 동기화는 이번 변경 범위에 포함되지 않았습니다.
