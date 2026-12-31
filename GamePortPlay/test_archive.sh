#!/bin/bash
# Run on macOS with Swift and Python 3, or Linux with libarchive-dev.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 - "$tmp" <<'PY'
import sys,pathlib,zipfile
d=pathlib.Path(sys.argv[1])
for name,files in [('ok',['demo.ipa','Documents/Data/sample.bin']),('traversal',['../bad']),('size',['file']),('collision',['existing']),('flat',[str(i) for i in range(129)])]:
    with zipfile.ZipFile(d/(name+'.zip'),'w',zipfile.ZIP_DEFLATED) as z:
        for f in files:z.writestr(f,b'game'*1000)
s=pathlib.Path('Store.swift').read_text()
(d/'main.swift').write_text('import Foundation\nenum Disk {static let fm=FileManager.default\n'+s[s.index('    static func valid('):s.index('    static func dir(')]+s[s.index('    static func unique('):s.index('    static func duplicate(')]+'}\n')
PY
cat >>"$tmp/main.swift" <<'SWIFT'
let d=URL(fileURLWithPath:CommandLine.arguments[1])
let existing=d.appendingPathComponent("existing")
try Data([1]).write(to:existing)
for name in ["traversal","size","collision","flat","ok"] {
    let f=d.appendingPathComponent(name+".zip")
    let result=try? Unpack.extract(f,limit:name=="size" ? 100:10000000)
    if name=="ok" {
        precondition(result?.documents==true)
        let b=try Data(contentsOf:d.appendingPathComponent("Data/sample.bin"))
        precondition(b.count==4000)
    } else { precondition(result==nil) }
    let saved=try Data(contentsOf:existing)
    precondition(saved==Data([1]))
    print("PASS",name)
}
SWIFT
swiftc -import-objc-header Archive.h Core.swift Unpack.swift "$tmp/main.swift" -larchive -o "$tmp/check"
"$tmp/check" "$tmp"
