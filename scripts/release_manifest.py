#!/usr/bin/env python3
"""Prepare a stable release only from a signed APK checked by the CI step."""
import argparse, hashlib, json, re, shutil
from pathlib import Path

REPO = 'ninkuk92/FieldOne-Releases'
PACKAGE = 'com.example.field_report_mvp'
MAX_BYTES = 250 * 1024 * 1024

def make_manifest(apk, badging, version, notes):
    m = re.fullmatch(r'(\d+\.\d+\.\d+)\+(\d+)', version)
    if not m: raise ValueError('Unexpected pubspec version')
    code = int(m[2])
    if code < 1: raise ValueError('Invalid version code')
    pkg = re.search(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging, re.M)
    if not pkg or pkg.groups() != (PACKAGE, str(code), m[1]):
        raise ValueError('APK package/version mismatch')
    size = apk.stat().st_size
    if not 0 < size <= MAX_BYTES: raise ValueError('APK size out of range')
    with apk.open('rb') as f: digest = hashlib.file_digest(f, 'sha256').hexdigest()
    name = f'FieldOne_BUILD{code}_FINAL.apk'
    return {'enabled': True, 'channel': 'stable', 'versionCode': code,
            'versionName': version, 'apkUrl': f'https://github.com/{REPO}/releases/download/build-{code}/{name}',
            'notes': notes, 'sizeBytes': size, 'sha256': digest}

def main():
    p = argparse.ArgumentParser(); p.add_argument('--apk',type=Path,required=True); p.add_argument('--badging',type=Path,required=True)
    p.add_argument('--output',type=Path,required=True); p.add_argument('--notes',required=True); args=p.parse_args()
    version = re.search(r'^version:\s*(\S+)', Path('pubspec.yaml').read_text(), re.M)[1]
    manifest = make_manifest(args.apk,args.badging.read_text(),version,args.notes)
    args.output.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(args.apk,args.output / manifest['apkUrl'].split('/')[-1])
    (args.output/'latest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')

if __name__ == '__main__': main()
