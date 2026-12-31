import hashlib, json, os, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
import publish_release

class PublishReleaseTests(unittest.TestCase):
    def run_case(self, digest_ok=True, body_ok=True):
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp); apk=d/'FieldOne_BUILD149_FINAL.apk'; apk.write_bytes(b'fixture')
            digest=hashlib.sha256(b'fixture').hexdigest()
            url='https://github.com/ninkuk92/FieldOne-Releases/releases/download/build-149/FieldOne_BUILD149_FINAL.apk'
            (d/'latest.json').write_text(json.dumps(dict(enabled=True,channel='stable',
                versionCode=149,versionName='0.9.6+149',apkUrl=url,notes='test',
                sizeBytes=7,sha256=digest)))
            releases=[]; calls=[]
            def gh(*args):
                calls.append(args)
                if args[:2]==('repo','view'): return '{"visibility":"PUBLIC"}'
                if args[0]=='api':
                    if '/tags/' in args[-1]: return json.dumps(releases[0])
                    return json.dumps([releases])
                if args[:2]==('release','create'):
                    releases.append(dict(tag_name='build-149',draft=True,prerelease=False,
                        body=(d/'latest.json').read_text() if body_ok else '{"versionCode":999}',
                        assets=[dict(name=apk.name,size=7,state='uploaded',
                          browser_download_url='https://github.com/ninkuk92/FieldOne-Releases/releases/download/untagged-123/'+apk.name,
                          digest='sha256:'+(digest if digest_ok else '0'*64)),
                          dict(name='latest.json',size=(d/'latest.json').stat().st_size,state='uploaded',
                            browser_download_url='https://github.com/ninkuk92/FieldOne-Releases/releases/download/untagged-123/latest.json',
                            digest='sha256:'+hashlib.sha256((d/'latest.json').read_bytes()).hexdigest())]))
                    return ''
                if args[:2]==('release','edit'):
                    releases[0]['draft']=False
                    releases[0]['assets'][0]['browser_download_url']=url
                    releases[0]['assets'][1]['browser_download_url']=url.rsplit('/',1)[0]+'/latest.json'
                    return ''
                raise AssertionError(args)
            with patch.dict(os.environ,{'GH_TOKEN':'fixture','RELEASE_DIR':tmp,'RELEASE_NOTES':'test'}), patch.object(publish_release,'gh',gh):
                try: publish_release.main()
                except SystemExit: 
                    if digest_ok and body_ok: raise
            return releases,calls
    def test_draft_untagged_url_is_not_a_failure(self):
        releases,calls=self.run_case()
        self.assertFalse(releases[0]['draft'])
        self.assertTrue(any(c[:2]==('release','edit') for c in calls))
    def test_bad_digest_never_publishes(self):
        releases,calls=self.run_case(False)
        self.assertTrue(releases[0]['draft'])
        self.assertFalse(any(c[:2]==('release','edit') for c in calls))
    def test_changed_manifest_body_never_publishes(self):
        releases,calls=self.run_case(body_ok=False)
        self.assertTrue(releases[0]['draft'])
        self.assertFalse(any(c[:2]==('release','edit') for c in calls))
if __name__=='__main__': unittest.main()
