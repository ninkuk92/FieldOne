#!/usr/bin/env python3
"""Publish only an approved CI artifact; never overwrite an existing release."""
import hashlib, json, os, re, subprocess
from pathlib import Path
from release_manifest import REPO

def gh(*args):
    return subprocess.check_output(['gh',*args],text=True)

def main():
    if not os.environ.get('GH_TOKEN'): raise SystemExit('Missing protected release token')
    d=Path(os.environ['RELEASE_DIR']); meta=d/'latest.json'
    data=json.loads(meta.read_text(encoding='utf-8'))
    notes=os.environ.get('RELEASE_NOTES','').strip()
    if not notes or len(notes)>10000: raise SystemExit('Release notes must be 1–10000 characters')
    data['notes']=notes; code=data['versionCode']; tag=f'build-{code}'
    apk=d/f'FieldOne_BUILD{code}_FINAL.apk'
    with apk.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
    if apk.stat().st_size!=data['sizeBytes'] or digest!=data['sha256']:
        raise SystemExit('APK changed after verification')
    if json.loads(gh('repo','view',REPO,'--json','visibility'))['visibility']!='PUBLIC':
        raise SystemExit('Distribution repository must be public for this updater; do not embed a token')
    releases=json.loads(gh('api','--paginate','--slurp',f'repos/{REPO}/releases?per_page=100'))
    for page in releases:
        for release in page:
            old=release['tag_name']; match=re.fullmatch(r'build-(\d+)',old)
            if old==tag or (match and not release['draft'] and not release['prerelease'] and int(match[1])>=code):
                raise SystemExit('Release exists or version is not increasing. Never overwrite.')
    meta.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
    # Draft first; failure leaves only a draft, not a visible stable update.
    gh('release','create',tag,str(apk),str(meta),'--repo',REPO,'--title',f'FieldOne BUILD{code}', '--notes-file',str(meta),'--draft')
    pages=json.loads(gh('api','--paginate','--slurp',f'repos/{REPO}/releases?per_page=100'))
    release=next((r for page in pages for r in page if r['tag_name']==tag),None)
    if not release: raise SystemExit('Draft release not found; remains unpublished')
    asset=next((a for a in release['assets'] if a['name']==apk.name),None)
    if not release['draft'] or not asset or asset['size']!=data['sizeBytes'] or asset['state']!='uploaded' or asset['browser_download_url']!=data['apkUrl']:
        raise SystemExit('Draft asset verification failed; remains unpublished')
    if asset.get('digest') and asset['digest']!='sha256:'+digest:
        raise SystemExit('GitHub asset digest mismatch; remains unpublished')
    gh('release','edit',tag,'--repo',REPO,'--draft=false','--latest')
    print(f'Published {REPO} {tag}')

if __name__=='__main__': main()
