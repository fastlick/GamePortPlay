"""Build overlay for LiveContainer 527ea7e. Modified by GamePort, 2026-12-31. AGPL-3.0."""
from pathlib import Path
import sys,plistlib,shutil,json
root=Path(sys.argv[1]).resolve()
ui=root/'LiveContainerSwiftUI'
here=Path(__file__).resolve().parent
def patch(path,a,b):
    f=root/path
    s=f.read_text()
    if s.count(a)!=1: raise RuntimeError(f"Upstream changed: {path} {a}")
    f.write_text(s.replace(a,b))
patch('xcconfigs/Global.xcconfig','com.kdt.livecontainer$(DEVELOPMENT_TEAM_SUFFIX)','com.fastlick.gameport.play.host$(DEVELOPMENT_TEAM_SUFFIX)')
project=root/'LiveContainer.xcodeproj/project.pbxproj'
project.write_text(project.read_text().replace('INFOPLIST_KEY_CFBundleDisplayName = LiveContainer;', 'INFOPLIST_KEY_CFBundleDisplayName = "GamePort Play";'))
plist=root/'LiveContainer/Info.plist' 
info=plistlib.loads(plist.read_bytes())
info.update(CFBundleDisplayName='GamePort Play',CFBundleShortVersionString='2.1.0',CFBundleVersion='210',
            GPHostVersion=info['CFBundleShortVersionString'],UIFileSharingEnabled=True,LSSupportsOpeningDocumentsInPlace=True)
plist.write_bytes(plistlib.dumps(info))
for path in root.glob('*/Info.plist'):
    if path.parent.name in ['LiveProcess','ShareExtension','LaunchAppExtension']:
        obj=plistlib.loads(path.read_bytes())
        obj.update(CFBundleShortVersionString='2.1.0',CFBundleVersion='210')
        path.write_bytes(plistlib.dumps(obj))
dest=ui/'GamePort'
dest.mkdir()
for name in ['Core.swift','Store.swift','Play.swift','Files.swift']:
    shutil.copy2(here/name,dest/name)
tabs=ui/'Models/LCTab.swift'
patch(tabs,'?? "apps" {','?? "gp" {')
patch(tabs,'id == "settings" ||','id == "settings" || id == "apps" || id == "gp" ||')
patch(tabs,'        items.append(LCTab(id: "apps", title: "lc.tabView.apps".loc,','''        items.insert(LCTab(id:"gp",title:"Play",systemImage:"gamecontroller.fill"),at:0)
        items.append(LCTab(id: "apps", title: "IPA",''')
patch(ui/'Views/LCTabView.swift','        case "apps":','''        case "gp":
            GamePortHub()
        case "apps":''')
patch(ui/'Utilities/Shared.swift','        case install(URL)','''        case install(URL)
        case gpPlay(String, String)''')
patch(ui/'Views/AppList/LCAppListOperations.swift','        switch request {','''        switch request {
        case .gpPlay(let path, let identifier):
            guard sharedModel.apps.contains(where: {
                Launch.matches(path:path,identifier:identifier,installedPath:$0.appInfo.relativeBundlePath,
                               installedID:$0.appInfo.bundleIdentifier(),hidden:$0.appInfo.isHidden,
                               locked:$0.appInfo.isLocked,needsJIT:$0.uiIsJITNeeded)
            }) else {showError("Game unavailable. Check IPA and JIT-less settings.");return}
            Task {await launchAppWithBundleId(bundleId:path, container:nil, forceJIT:false)}''')
patch(ui/'App/AppDelegate.swift','    func application(_ application: UIApplication, didFinishLaunchingWithOptions','''    func application(_ application:UIApplication,handleEventsForBackgroundURLSession identifier:String,completionHandler:@escaping ()->Void) {
        if identifier=="com.fastlick.play.v2.transfers" {Transfers.shared.completion=completionHandler}
        else {completionHandler()}
    }
    func application(_ application: UIApplication, didFinishLaunchingWithOptions''')
icons=root/'Resources/Assets.xcassets/AppIcon.appiconset'
for image in json.loads((icons/'Contents.json').read_text())['images']:
    if 'filename' in image: shutil.copyfile(here/'out/AppIcon.png',icons/image['filename'])
assert 'forceJIT:false' in (ui/'Views/AppList/LCAppListOperations.swift').read_text()
assert 'host.appRequest = .gpPlay(' in (dest/'Play.swift').read_text()
assert 'host.appRequest = .install(' in (dest/'Files.swift').read_text()
assert 'LCAppListView()' in (ui/'Views/LCTabView.swift').read_text()
print('Integrated GamePort Play 2.1 and LiveContainer',info['GPHostVersion'])

# Keep fallback extension lookup and application metadata scoped to this host.
for component in ['LiveContainerSwiftUI/Utilities/LCUtils.m','LiveContainer/LivePlugInSupport/NSExtension+GuestHooks.m']:
    patch(component,'@"com.kdt.livecontainer" stringByAppendingPathExtension:', '@"com.fastlick.gameport.play.host" stringByAppendingPathExtension:')
patch('LiveContainerSwiftUI/Utilities/LCUtils.m','Apps/com.kdt.livecontainer/App.app/Info.plist','Apps/com.fastlick.gameport.play.host/App.app/Info.plist')
