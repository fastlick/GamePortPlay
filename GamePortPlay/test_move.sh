#!/bin/bash
set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
python3 - "$d" <<'PY'
from pathlib import Path
import sys
s=Path("Store.swift").read_text()
m=Path("GPMove.swift").read_text()
(Path(sys.argv[1])/"Migration.swift").write_text("import Foundation\nimport CryptoKit\n"+s[s.index("struct Profile"):s.index("struct Entry")]+ "enum Disk {\n"+s[s.index("    static func valid("):s.index("    static func dir(")]+"}\n"+m[m.index("struct GPTransferIndex"):m.index("struct GPMoveView")])
PY
cat > "$d/main.swift" <<'SWIFT'
import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1])
let src=root.appendingPathComponent("source"),dst=root.appendingPathComponent("target")
let path="GamePort/demo"
let file=src.appendingPathComponent(path+"/save.bin")
let fm=FileManager.default
try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
try fm.createDirectory(at:dst,withIntermediateDirectories:true)
let bytes=Data([1,2,3])
try bytes.write(to:file)
let spec=GPTransferIndex(roots:[path],profiles:[:],custom:[])
let n=try spec.prepare(src)
let decoded=try JSONDecoder().decode(GPTransferIndex.self,from:Data(contentsOf:src.appendingPathComponent(GPTransferIndex.filename)))
precondition(decoded.entries.first?.path=="GamePort/demo/save.bin")
precondition(n==1)
try Data([0]).write(to:file)
precondition((try? GPTransferIndex.restore(src,dst))==nil)
try bytes.write(to:file)
_=try GPTransferIndex.restore(src,dst)
precondition((try? GPTransferIndex.restore(src,dst))==nil)
precondition((try? GPTransferIndex.location(dst,"../bad"))==nil)
let read=try Data(contentsOf:dst.appendingPathComponent(path+"/save.bin"))
precondition(read==bytes && fm.fileExists(atPath:file.path))
print("PASS migration copy, changed data rejection, collision and path checks")
SWIFT
swiftc Core.swift "$d/Migration.swift" "$d/main.swift" -o "$d/check"
"$d/check" "$d"
