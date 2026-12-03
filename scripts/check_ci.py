#!/usr/bin/env python3
"""Source assertions for CI routing. Not execution of Actions or Flutter."""
from pathlib import Path
r=Path(__file__).resolve().parents[1]
ci=(r/'.github/workflows/flutter.yml').read_text(); release=(r/'.github/workflows/release.yml').read_text()
checks={
 'PR and main verification only': 'pull_request:\n    branches: [main]\n  push:\n    branches: [main]' in ci,
 'manual APK input': 'build_apk:' in ci and 'default: true' in ci,
 'manual guard for cache/build/upload': ci.count("if: github.event_name == 'workflow_dispatch' && inputs.build_apk == true")==3,
 'independent automatic/manual concurrency': '${{ github.event_name }}' in ci and 'cancel-in-progress: true' in ci,
 'full test gate before build': ci.index('flutter pub get --enforce-lockfile')<ci.index('flutter analyze --no-pub')<ci.index('flutter test --no-pub')<ci.index('flutter build apk --debug --no-pub'),
 'all three offline checks plus CI check': all(x in ci for x in ['VALIDATE_SOURCE_6_PASSES.py','check_collaboration.py','check_update.py','check_ci.py']),
 'Flutter and pub caches': 'cache: true' in ci and 'pub-cache: true' in ci,
 'Gradle cache': 'gradle/actions/setup-gradle@v4' in ci,
 'ABI choice and unknown rejected': all(x in ci for x in ['android-arm64','android-x64','universal)','exit 1']),
 'artifact required': 'if-no-files-found: error' in ci and 'retention-days: 14' in ci,
 'no signing secrets in test CI': 'secrets.' not in ci,
 'release remains manual main approval': 'workflow_dispatch:' in release and "github.ref == 'refs/heads/main' && inputs.public_distribution_approved == true" in release,
 'release full validation then signing and publishing': 'needs: verify' in release and release.index('flutter test --no-pub')<release.index('flutter build apk --release')<release.index('apksigner')<release.index('scripts/publish_release.py'),
 'signing job Gradle cache read-only': 'cache-read-only: true' in release,
 'production protection and cleanup': 'environment: fieldone-production' in release and 'if: always()' in release and 'rm -f android/key.properties' in release,
}
for k,v in checks.items(): print(('PASS' if v else 'FAIL')+': '+k)
if not all(checks.values()): raise SystemExit(1)
print(f'{len(checks)} CI source assertions passed; real CI not run.')
