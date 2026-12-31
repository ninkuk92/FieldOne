#!/usr/bin/env python3
"""Publish an approved, verified release. Never replace existing assets."""
import hashlib, json, os, re, subprocess
from pathlib import Path
from release_manifest import REPO

def gh(*args):
    return subprocess.check_output(['gh',*args],text=True)

def file_digest(path):
    with path.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()

def verify_assets(release, files, *, published=False):
    assets={a['name']:a for a in release.get('assets',[])}
    for path, expected_url in files:
        a=assets.get(path.name)
        if not a or a.get('size')!=path.stat().st_size or a.get('state')!='uploaded':
            raise SystemExit('Release asset missing or incomplete; not publishing')
        if a.get('digest')!='sha256:'+file_digest(path):
            raise SystemExit('Release asset digest missing or mismatched; not publishing')
        # GitHub may use an untagged URL while a release is a draft.
        if published and a.get('browser_download_url')!=expected_url:
            raise SystemExit('Published asset URL mismatch; inspect release')

def main():
    if not os.environ.get('GH_TOKEN'): raise SystemExit('Missing protected release token')
    d=Path(os.environ['RELEASE_DIR']); meta=d/'latest.json'
    data=json.loads(meta.read_text(encoding='utf-8'))
    notes=os.environ.get('RELEASE_NOTES','').strip()
    if not notes or len(notes)>10000: raise SystemExit('Release notes must be 1–10000 characters')
    data['notes']=notes; code=data['versionCode']; tag=f'build-{code}'
    apk=d/f'FieldOne_BUILD{code}_FINAL.apk'
    if apk.stat().st_size!=data['sizeBytes'] or file_digest(apk)!=data['sha256']:
        raise SystemExit('APK changed after verification')
    if json.loads(gh('repo','view',REPO,'--json','visibility'))['visibility']!='PUBLIC':
        raise SystemExit('Distribution repository must be public for this updater')
    meta.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
    pages=json.loads(gh('api','--paginate','--slurp',f'repos/{REPO}/releases?per_page=100'))
    same_draft=None
    for page in pages:
        for release in page:
            old=release['tag_name']; match=re.fullmatch(r'build-(\d+)',old)
            if old==tag and release['draft'] and not release['prerelease']:
                same_draft=release
            elif old==tag or (match and not release['draft'] and not release['prerelease'] and int(match[1])>=code):
                raise SystemExit('Release exists or version is not increasing. Never overwrite.')
    if same_draft is None:
        gh('release','create',tag,str(apk),str(meta),'--repo',REPO,'--title',f'FieldOne BUILD{code}',
           '--notes-file',str(meta),'--draft')
        pages=json.loads(gh('api','--paginate','--slurp',f'repos/{REPO}/releases?per_page=100'))
        same_draft=next((r for page in pages for r in page if r['tag_name']==tag),None)
    if not same_draft or not same_draft['draft']:
        raise SystemExit('Draft release not found; inspect before retrying')
    manifest_url=f'https://github.com/{REPO}/releases/download/{tag}/latest.json'
    files=[(apk,data['apkUrl']),(meta,manifest_url)]
    # An existing draft is resumed only when both exact local assets match.
    # Never delete or replace another draft or its files.
    verify_assets(same_draft,files)
    # The app reads the release body as its manifest. A matching asset alone
    # does not establish that the draft body is safe or up to date.
    try:
        body = json.loads(same_draft.get('body') or '')
    except (ValueError, TypeError):
        raise SystemExit('Draft body is not a valid manifest; not publishing')
    if body != data:
        raise SystemExit('Draft body differs from latest.json; not publishing')
    gh('release','edit',tag,'--repo',REPO,'--draft=false','--latest')
    published=json.loads(gh('api',f'repos/{REPO}/releases/tags/{tag}'))
    if published.get('draft') or published.get('prerelease'):
        raise SystemExit('Release is not stable; inspect release')
    verify_assets(published,files,published=True)
    print(f'Published {REPO} {tag}')

if __name__=='__main__': main()
