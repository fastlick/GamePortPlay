#!/bin/bash
set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
cat > "$d/Demo.swift" <<'SWIFT'
import UIKit
import WebKit
@main final class App:UIResponder,UIApplicationDelegate {
 var window:UIWindow?
 func application(_ application:UIApplication,didFinishLaunchingWithOptions launchOptions:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
    let w=UIWindow(frame:UIScreen.main.bounds)
    let vc=UIViewController()
    let web=WKWebView()
    vc.view=web;w.rootViewController=vc;window=w;w.makeKeyAndVisible()
    for folder in ["www","public"] {
        if let page=Bundle.main.url(forResource:"index",withExtension:"html",subdirectory:folder){
            web.loadFileURL(page,allowingReadAccessTo:page.deletingLastPathComponent());break
        }
    }
    return true
 }
}
SWIFT
xcrun -sdk iphoneos swiftc -parse-as-library -target arm64-apple-ios18.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" "$d/Demo.swift" -o out/Demo
python3 web_demo.py
cat > "$d/main.swift" <<'SWIFT'
import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1])
var ids=Set<UUID>()
for name in ["Orbit","Pulse"] {
    let report=try GPInspect.read(URL(fileURLWithPath:"out/WebDemos/"+name+".ipa"))
    precondition(report.web && report.format.contains("ARM64"))
    print("PASS ARM64 and HTML inspection",name)
    let pack=try WebPack.unpack(URL(fileURLWithPath:"out/WebDemos/"+name+".ipa"),into:root)
    ids.insert(pack.id)
    let dir=root.appendingPathComponent(pack.id.uuidString)
    precondition(pack.title==name && FileManager.default.fileExists(atPath:dir.appendingPathComponent("site/index.html").path))
    precondition(!FileManager.default.fileExists(atPath:dir.appendingPathComponent("Demo").path))
}
precondition(ids.count==2)
for f in ["bad","native"] {precondition((try? WebPack.unpack(URL(fileURLWithPath:"out/"+f+".ipa"),into:root))==nil)}
precondition((try? WebPack.unpack(URL(fileURLWithPath:"out/WebDemos/Pulse.ipa"),into:root,limit:100))==nil)
print("PASS independent web games, native rejection, traversal and size limits")
SWIFT
swiftc -import-objc-header Archive.h Core.swift GPInspect.swift WebPack.swift "$d/main.swift" -larchive -o "$d/check"
"$d/check" "$d/games"
rm out/bad.ipa out/native.ipa
