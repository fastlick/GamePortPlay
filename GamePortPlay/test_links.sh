#!/bin/bash
set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
python3 - "$d" <<'PY'
import sys,zipfile,plistlib
with zipfile.ZipFile(sys.argv[1]+'/demo.ipa','w') as z:
 for name,schemes in [('PlugIns/Extra.appex/',['ignored']),('',['SampleGame','samplegame','file','https','shortcuts','demo://command','itms-services'])]:
  z.writestr('Payload/Game.app/'+name+'Info.plist',plistlib.dumps(dict(CFBundleIdentifier='demo',CFBundleURLTypes=[dict(CFBundleURLSchemes=schemes)]),fmt=plistlib.FMT_BINARY))
PY
cat > "$d/main.swift" <<'SWIFT'
import Foundation
let schemes=try GPStandalone.scan(URL(fileURLWithPath:CommandLine.arguments[1]))
precondition(schemes==["samplegame"])
precondition(GPLink.url("samplegame")?.absoluteString=="samplegame://")
precondition(GPLink.url("sms")==nil && GPLink.url("test?token=x")==nil)
print("PASS standalone IPA metadata and scheme filters")
SWIFT
swiftc -import-objc-header Archive.h Core.swift GPStandalone.swift "$d/main.swift" -larchive -o "$d/check"
"$d/check" "$d/demo.ipa"
