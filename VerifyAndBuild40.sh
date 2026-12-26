#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/check"; rmdir "$tmp"' EXIT
swiftc iOS/App/LocalGrammar.swift Checks.swift -o "$tmp/check"
"$tmp/check"
swiftc -frontend -parse iOS/App/*.swift
python3 Simulator.py .
bash BuildUnsigned.sh
python3 - <<'PY'
import zipfile,plistlib
with zipfile.ZipFile('DiveOffline-unsigned.ipa') as z:
    base='Payload/DiveOffline.app/'
    assert str(plistlib.loads(z.read(base+'Info.plist'))['CFBundleVersion'])=='40'
    assert len([n for n in z.namelist() if n.startswith(base+'PlugIns/') and n.endswith('.appex/Info.plist')])==2
    assert z.testzip() is None
PY
