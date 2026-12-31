#!/usr/bin/env python3
"""Offline source consistency checks; not a Dart compiler or runtime test."""
from pathlib import Path
import re, json
root = Path(__file__).resolve().parents[1]
def read(p): return (root/p).read_text(encoding='utf-8-sig')
def check(ok, msg):
    if not ok: raise SystemExit('FAIL: '+msg)
    print('PASS: '+msg)
version = re.search(r'^version:\s*(\S+)',read('pubspec.yaml'),re.M).group(1)
num=version.split('+')[-1]
check(f"appBuildLabel = '{version}'" in read('lib/main.dart') and '현재 버전:' in read('lib/main.dart'),'app displayed version')
ps=f'BUILD{num}_APK_BUILDER.ps1'
check(f"$ExpectedAppVersion = '{version}'" in read(ps),'Windows builder version')
for p in ('00_START_APK_BUILD.cmd','01_FINAL_UPDATE_APK_BUILD.cmd'):
    check(ps in read(p) and f'BUILD{num}' in read(p),p+' version')
b=read('lib/building/building_ui.dart')
report=b.split('void _openBuildingReport(',1)[1].split('void _openBuildingEstimatePreview(',1)[0]
groups=b.split('get _surveyGroups {',1)[1].split('@override',1)[0]
check(re.search(r'final target\s*=\s*subset\s*\?\?\s*_items',report) is not None
      and 'buildingReportPage(meta, target, totalSurveyGroups: _surveyGroups.length)' in report
      and 'subset' not in groups,
      'building report passes only selected survey to HWPX builder')
check('건축 조사 등록' in read('test/build135_widget_regression_test.dart') and '건축 조사 등록' in b,'building UI test label')
for p in ('AGENTS.md','HANDOVER.md','CHANGELOG.md','KNOWN_ISSUES.md','.github/pull_request_template.md','android/gradlew','android/gradle/wrapper/gradle-wrapper.jar'):
    check((root/p).is_file(),p)
for p in ('fieldone_updates_deploy/fieldone-updates/latest.json','update_distribution_template/fieldone-updates/latest.json'):
    check(json.loads(read(p))['enabled'] is False,p+' disabled')
check(not any(p.is_file() and (p.suffix.lower() in {'.jks','.keystore','.apk','.aab'} or p.name=='key.properties') for p in root.rglob('*')),'no APK or signing material in source')
print('Static consistency only; Flutter analyze/test/build still required.')
