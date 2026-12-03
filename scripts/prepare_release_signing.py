#!/usr/bin/env python3
"""Create transient signing config from protected CI environment secrets."""
import base64, os
from pathlib import Path

def java_property(value):
    return ''.join('\\u%04x' % int.from_bytes(unit, 'big') for unit in
                   (value.encode('utf-16-be')[i:i+2] for i in range(0, len(value.encode('utf-16-be')), 2)))

def main():
    required = ('KEY_B64', 'STORE_PASSWORD', 'KEY_ALIAS', 'KEY_PASSWORD', 'RUNNER_TEMP')
    if not all(os.environ.get(k) for k in required):
        raise SystemExit('Original signing secrets are required; no fallback key.')
    key = Path(os.environ['RUNNER_TEMP']) / 'fieldone-original.jks'
    key.write_bytes(base64.b64decode(''.join(os.environ['KEY_B64'].split()), validate=True))
    key.chmod(0o600)
    if not key.stat().st_size:
        raise SystemExit('Empty keystore')
    props = {'storeFile': str(key), 'storePassword': os.environ['STORE_PASSWORD'],
             'keyAlias': os.environ['KEY_ALIAS'], 'keyPassword': os.environ['KEY_PASSWORD']}
    dest = Path('android/key.properties')
    dest.write_text(''.join(f'{k}={java_property(v)}\n' for k, v in props.items()), encoding='ascii')
    dest.chmod(0o600)

if __name__ == '__main__': main()
