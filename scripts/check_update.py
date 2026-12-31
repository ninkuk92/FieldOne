#!/usr/bin/env python3
"""Offline assertions and executable manifest tests; NOT Flutter/Android runtime tests."""
from pathlib import Path
import tempfile, hashlib, json, re, xml.etree.ElementTree as ET
from release_manifest import make_manifest
root=Path(__file__).resolve().parents[1]
def read(path): return (root/path).read_text(encoding='utf-8-sig')
checks=0
def check(ok,name):
    global checks
    if not ok: raise SystemExit('FAIL: '+name)
    checks+=1; print('PASS: '+name)
main=read('lib/main.dart'); service=read('lib/update/fieldone_update_service.dart')
kt=read('android/app/src/main/kotlin/com/example/field_report_mvp/MainActivity.kt')
ci=read('.github/workflows/release.yml'); pub=read('pubspec.yaml'); lock=read('pubspec.lock')
version=re.search(r'^version:\s*(\S+)',pub,re.M)[1]
check(f"appBuildLabel = '{version}'" in main and '현재 버전:' in main,'version display')
check('Timer.periodic(const Duration(hours: 1)' in main and '_updateTimer?.cancel()' in main,'foreground timer and disposal')
check('AppLifecycleState.resumed' in main and '_lastUpdateCheck' in main,'resume recheck')
check('ModalRoute.of(context)?.isCurrent' in main and 'PopScope(canPop: false' in main,'home only and modal update')
check('attempt <= 3' in service and 'partial.rename(dest.path)' in service,'retry and atomic APK write')
check('sha256.bind' in service and 'release.sizeBytes' in service,'APK checksum/size')
check('followRedirects = false' in service and 'isApprovedRedirect(next)' in service,'manual HTTPS redirects')
check('prerelease' in service and 'com.example.field_report_mvp' in service,'stable channel only')
check(main.index('FieldOneUpdateService.backup(snapshot)') < main.index('FieldOneUpdateService.install(apk, release)'),'backup before install')
check('prefs.reload()' in main and 'prefs.getKeys()' in main and 'projects_v1' in main,'all preference records snapshot')
backup=read('android/app/src/main/kotlin/com/example/field_report_mvp/UpdateBackup.kt')
check('UpdateBackup.create' in kt and all(x in backup for x in ('app_flutter','shared_prefs','databases','ZipOutputStream','partial.renameTo(target)','drop(2)','CRC32')),'private archive, CRC and retention')
check('currentCerts == incomingCerts' in kt and 'version(incoming) > version(installed)' in kt,'native certificate/package/version guard')
check('canRequestPackageInstalls()' in kt and 'ACTION_MANAGE_UNKNOWN_APP_SOURCES' in kt,'Android installation approval')
xml=ET.fromstring(read('android/app/src/main/AndroidManifest.xml'))
check(any(e.attrib.get('{http://schemas.android.com/apk/res/android}name')=='android.permission.REQUEST_INSTALL_PACKAGES' for e in xml.findall('uses-permission')),'installer permission declared')
check('applicationIdSuffix = ".notebooktest"' in read('android/app/build.gradle.kts'),'test package separate')
check('crypto: 3.0.8' in pub and re.search(r'crypto:\s*\n\s*dependency: "direct main"',lock),'crypto locked direct dependency')
check('needs: verify' in ci and 'environment: fieldone-production' in ci and 'inputs.public_distribution_approved == true' in ci,'approved release and CI dependency')
check('apksigner' in ci and 'EXPECTED_CERT' in ci and 'aapt' in ci,'release signature and package checks')
check(ci.index('flutter test --no-pub') < ci.index('flutter build apk --release') < ci.index('scripts/publish_release.py'),'test/sign/publish order')
check("'--draft'" in read('scripts/publish_release.py') and "'--draft=false'" in read('scripts/publish_release.py'),'draft then publish')
check('FIELDONE_RELEASE_TOKEN' not in service and 'GH_TOKEN' not in service,'no app distribution credential')
with tempfile.TemporaryDirectory() as tmp:
    apk=Path(tmp)/'test.apk'; apk.write_bytes(b'fixture only, not APK')
    good="package: name='com.example.field_report_mvp' versionCode='144' versionName='0.9.6'"
    manifest=make_manifest(apk,good,'0.9.6+144','test')
    check(manifest['sha256']==hashlib.sha256(apk.read_bytes()).hexdigest() and manifest['sizeBytes']==apk.stat().st_size,'executable manifest hash and size fixture')
    check(manifest['apkUrl'].endswith('/build-144/FieldOne_BUILD144_FINAL.apk'),'manifest URL matches client')
    for label,bad in [('wrong package',good.replace('field_report_mvp','field_report_mvp.notebooktest')),('wrong version',good.replace("'144'","'143'")),('wrong version name',good.replace('0.9.6','0.9.5'))]:
        try: make_manifest(apk,bad,'0.9.6+144','test')
        except ValueError: check(True,'reject '+label)
        else: check(False,'reject '+label)
print(f'{checks} offline assertions/fixture checks passed. Flutter/Android runtime not exercised.')
