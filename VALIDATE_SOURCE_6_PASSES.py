#!/usr/bin/env python3
"""Offline, static source audit only. Not a substitute for Flutter analyze/test, emulator or device testing."""
from pathlib import Path
import json,re,zipfile,xml.etree.ElementTree as ET
from collections import Counter
root=Path(__file__).resolve().parent
lib=root/'lib'
errors=[]
reports=[]
def ck(ok,msg):
    if not ok: errors.append(msg)
def pass_report(label,checks,fn):
    before=len(errors)
    fn()
    reports.append({'pass':label,'checks':checks,'outcome':'PASS' if len(errors)==before else 'FAIL','new_errors':errors[before:]})

# 1) File/archive & HWPX validation (document bytes are not visually reviewed).
def assets():
    pub=(root/'pubspec.yaml').read_text()
    paths=re.findall(r'^\s+- (assets/[^\s]+)$',pub,re.M)
    ck(len(paths)>=10,'Asset declaration count low')
    for path in paths:ck((root/path).exists(),f'Missing Flutter asset: {path}')
    templates=list((root/'assets/hwpx').glob('*.hwpx'))
    ck(len(templates)>=7,'Missing HWPX templates')
    for file in templates:
        try:
            with zipfile.ZipFile(file) as z:
                ck(z.testzip() is None,f'Corrupt HWPX: {file.name}')
                for name in z.namelist():
                    if name.endswith('.xml'):
                        try: ET.fromstring(z.read(name))
                        except ET.ParseError:errors.append(f'Invalid HWPX XML: {file.name}: {name}')
        except Exception as e:errors.append(f'HWPX open failed: {file.name}: {e}')
pass_report('1/6 resources & HWPX package',len(list((root/'assets').rglob('*'))),assets)

# 2) Dart relative imports & test/source existence.
def syntax_resources():
    darts=list(lib.rglob('*.dart'))
    ck(len(darts)>=35,'Not enough Dart modules')
    for dart in darts:
        txt=dart.read_text(encoding='utf-8-sig')
        for imp in re.findall(r"(?:import|export|part)\s+'(\.{1,2}/[^']+)'",txt):
            ck((dart.parent/imp).resolve().exists(),f'Missing import: {dart.name} -> {imp}')
    ck(len(list((root/'test').glob('*test.dart')))>=15,'Regression test suite missing')
pass_report('2/6 Dart imports, modules & test inventory',57,syntax_resources)

# 3) Independent surveys + safe device UI.
def discipline_routes():
    main=(lib/'main.dart').read_text()
    ck("_openSurveySection('mechanical')" in main,'Mechanical direct-entry route missing')
    ck("_openSurveySection('other')" in main,'Dredging direct-entry route missing')
    ck('ElectricalDraftPage(' in main and 'BuildingSurveyPage(' in main,'Electrical/building routes missing')
    for p in ['main.dart','survey_location_map.dart','building/building_ui.dart','electrical/electrical_ui.dart','electrical/panel_ui.dart','electrical/work_ui.dart']:
        ck('SafeArea' in (lib/p).read_text(),f'Safe area not found: {p}')
    ck('진공펌프 진공 형성 여부' in main and '밸브류 지수 가능 여부' in main,'Pump diagnostics missing')
    building=(lib/'building/building_catalog.dart').read_text()
    for term in ('fire_door','fire_shutter','rolling_shutter','shutter_housing','window_hardware','door_threshold'):
        ck(f"'{term}'" in building,f'Missing building repair kind: {term}')
pass_report('3/6 survey navigation, bottom insets & building/pump coverage',12,discipline_routes)

# 4) Map storage/backup/data protection.
def backup():
    backup=(lib/'review/project_backup.dart').read_text()
    review=(lib/'review/review_ui.dart').read_text()
    mapstore=(lib/'survey_location_map.dart').read_text()
    ck('fieldone_survey_map_v1_' in backup and 'isSurveyMapKey' in backup,'Map metadata absent from project backup')
    ck('prefs.getKeys()' in review and 'isSurveyMapKey' in review,'Map records not read into backup')
    ck('SurveyLocationMap.fromJson(decoded)' in backup,'Map schema not checked before restore')
    ck('schemaVersion' in mapstore and 'copyWith' in mapstore,'Versioned map records missing')
    ck('if (_locked) return false' in mapstore,'Corrupt map overwrite lock missing')
    ck('사진 파일은 포함되지 않습니다' in review,'Portable-photo limitation not disclosed')
    ck('BUILD128 - 프로젝트별 위치도 메타데이터' in (root/'test/build120_review_backup_test.dart').read_text(),'Map backup regression test missing')
pass_report('4/6 per-survey maps, backup & non-destructive restores',7,backup)

# 5) Price data coherence & historical source separation.
def prices():
    db=json.loads((root/'assets/data/price_catalog_2026.json').read_text())
    rows=db.get('entries',[])
    ck(len(rows)==db['count']==10234,'2026 price record count mismatch')
    ids=[r['id'] for r in rows]
    ck(len(ids)==len(set(ids)),'Duplicate price IDs')
    src=Counter(r.get('source') for r in rows)
    for key,count in db['sources'].items():ck(src[key]==count,f'Price source count mismatch: {key}')
    ck(src['2026 설계단가']==4027,'2026 design material source count mismatch')
    for r in rows:
        for key in ('material','labor','expense'):
            v=r.get(key,0)
            if not isinstance(v,(int,float)) or v<0:
                errors.append('Invalid price field in '+str(r.get('id')));break
    pump=(lib/'pump_repair_catalog.dart').read_text()
    ck('2020.11' in pump,'Historical pump labor productivity source must remain identified')
    ck('2026' in (lib/'price_catalog.dart').read_text(),'Price catalog missing source year metadata')
pass_report('5/6 2026 unit prices & legacy pump labor provenance',10234,prices)

# 6) Privacy & build-result gating.
def build_gate():
    ps=(root/'BUILD149_APK_BUILDER.ps1').read_text(encoding='utf-8-sig')
    app=(root/'android/app/build.gradle.kts').read_text()
    photo=(lib/'photo_storage_native.dart').read_text()
    tests=(root/'test/photo_storage_guard_test.dart').read_text()
    ck("@('analyze','--no-fatal-infos','--no-fatal-warnings')" in ps,'Flutter analyze not mandatory')
    ck("@('test','--no-pub')" in ps,'Flutter test not mandatory')
    ck("@('build','apk',$buildMode,'--no-pub')" in ps,'Debug build not gated')
    ck('applicationIdSuffix = ".notebooktest"' in app,'Debug installation may replace existing app')
    ck('isSafeManagedPhotoPath' in photo and 'p.isWithin' in photo,'Managed photo path guard missing')
    ck('traversal' in tests and 'outside' in tests,'Path traversal regression test missing')
    ck('MAPS_API_KEY' not in app,'Unexpected embedded API credentials')
pass_report('6/6 safe photo delete & strict Windows APK build gate',7,build_gate)

report={'scope':'offline static audit; Flutter compiler/Android runtime and map server inaccessible',
        'total_passes':len(reports),'passes':reports,'errors':errors,
        'result':'STATIC PASS' if not errors else 'STATIC FAIL'}
(root/'STATIC_VALIDATION_RESULTS.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
(root/'STATIC_VALIDATION_RESULTS.txt').write_text('\n'.join(f"{p['pass']}: {p['outcome']} ({p['checks']} checks/records)" for p in reports)+'\n'+('\n'.join(errors) if errors else 'All static gates passed. Flutter build not verified.'))
for p in reports:print(f"{p['pass']}: {p['outcome']}")
for e in errors[:25]:print('ERROR:',e)
print(report['result'])
raise SystemExit(1 if errors else 0)
