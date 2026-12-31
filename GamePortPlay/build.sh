#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
host=$(cd "$1";pwd)
if [[ -e "$host/.git" ]]; then
  test "$(git -C "$host" rev-parse HEAD)" = 527ea7ec64b4a2ac9de4016cc7d20969a32e81f1
  test "$(git -C "$host/litehook" rev-parse HEAD)" = a7e9f599d7f0b3d77008ad62bf10cb10dab6eca9
else
  (cd "$host"; shasum -a 256 -c ../Host-SHA256.txt > /dev/null)
fi
mkdir -p out
if [[ -d /Applications/Xcode_27.2.app ]]; then export DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer; fi
ls /Applications | grep Xcode
xcodebuild -version
swiftc Core.swift GPProfile.swift VerifyProfile.swift -o out/profile-check
out/profile-check
bash test_move.sh
bash test_links.sh
bash test_web.sh
swiftc Core.swift Verify.swift -o out/check
out/check sample.txt out/catalog.json
if curl -fLsS --max-time 20 https://fastlick.github.io/gameport/ -o out/site && out/check out/site out/live.json; then
  cp out/live.json out/catalog.json
fi
python3 bundle.py out
python3 integrate.py "$host"
here=$PWD
(
 cd "$host"
 xcodebuild archive -archivePath "$here/out/archive" -scheme LiveContainer -project LiveContainer.xcodeproj -sdk iphoneos -arch arm64 -configuration Release -onlyUsePackageVersionsFromResolvedFile IPHONEOS_DEPLOYMENT_TARGET=18.0 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO > "$here/out/build.log" 2>&1
) || { grep -i -E 'error:|fatal:|failed|requires Xcode' out/build.log | cut -c1-400 | head -60 || true; tail -14 out/build.log | cut -c1-330; exit 1; }
app=out/Payload/LiveContainer.app
mkdir -p out/Payload
ditto out/archive.xcarchive/Products/Applications/LiveContainer.app "$app"
if [[ -d "$app/Frameworks/SideStoreSupport.framework" ]]; then mv "$app/Frameworks/SideStoreSupport.framework" out/; fi
cp out/catalog.json "$host/LICENSE" "$app/"
cp -R out/WebDemos "$app/"
if [[ ! -f "$app/PrivacyInfo.xcprivacy" ]]; then cp out/PrivacyInfo.xcprivacy "$app/"; fi
cp README.md "$app/GamePort-Source.txt"
ui="$app/Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI"
test "$(xcrun lipo -archs "$app/LiveContainer")" = arm64
test "$(xcrun lipo -archs "$ui")" = arm64
xcrun otool -L "$ui" > out/verification.txt
python3 - "$app" <<'PY' | tee -a out/verification.txt
import plistlib,json,sys,pathlib
app=pathlib.Path(sys.argv[1])
p=plistlib.loads((app/'Info.plist').read_bytes())
assert p['CFBundleDisplayName']=='GamePort Play'
assert p['CFBundleIdentifier']=='com.fastlick.gameport.play.host'
assert p['CFBundleShortVersionString']=='2.9.0'
assert p['MinimumOSVersion']=='18.0'
assert len(json.loads((app/'catalog.json').read_bytes()))>20
ui=(app/'Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI').read_bytes()
assert b'GamePortHub' in ui and b'LCAppModel' in ui
assert (app/"Frameworks/TestJITLess.dylib").is_file()
assert not list(app.rglob('*.p12'))
print('PASS integrated library + LiveContainer model',p['GPHostVersion'])
PY
if [[ -e "$host/.git" ]]; then
  mkdir -p out/Source/GamePortPlay out/Source/Host
  cp *.swift *.h *.py *.sh *.md sample.txt out/Source/GamePortPlay/
  cp ../.github/workflows/play.yml out/Source/
  cp "$host/LICENSE" out/Source/
  git -C "$host" archive HEAD | tar -xf - -C out/Source/Host
  mkdir -p out/Source/Host/litehook
  git -C "$host/litehook" archive HEAD | tar -xf - -C out/Source/Host/litehook
  (cd out/Source/Host; find . -type f -exec shasum -a 256 {} + > ../Host-SHA256.txt)
fi
cd out
ditto -c -k --keepParent Payload GamePort-Play-2.9.0-unsigned.ipa
if [[ -d Source ]]; then ditto -c -k --keepParent Source GamePort-Play-2.9.0-Source.zip; fi
unzip -tq GamePort-Play-2.9.0-unsigned.ipa
shopt -s nullglob
shasum -a 256 *.ipa *Source.zip | tee SHA256.txt
