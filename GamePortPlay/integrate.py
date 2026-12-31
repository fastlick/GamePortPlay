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
info.update(CFBundleDisplayName='GamePort Play',CFBundleShortVersionString='2.3.0',CFBundleVersion='230',
            GPHostVersion=info['CFBundleShortVersionString'],UIFileSharingEnabled=True,LSSupportsOpeningDocumentsInPlace=True)
plist.write_bytes(plistlib.dumps(info))
for path in root.glob('*/Info.plist'):
    if path.parent.name in ['LiveProcess','ShareExtension','LaunchAppExtension']:
        obj=plistlib.loads(path.read_bytes())
        obj.update(CFBundleShortVersionString='2.3.0',CFBundleVersion='230')
        path.write_bytes(plistlib.dumps(obj))
dest=ui/'GamePort'
dest.mkdir()
for name in ['Core.swift','Store.swift','Play.swift','Files.swift','Unpack.swift','Provider.swift']:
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
assert 'lib.queueFiles([url]' in (dest/'Files.swift').read_text()
assert 'LCAppListView()' in (ui/'Views/LCTabView.swift').read_text()
print('Integrated GamePort Play 2.3 and LiveContainer',info['GPHostVersion'])

# Keep fallback extension lookup and application metadata scoped to this host.
for component in ['LiveContainerSwiftUI/Utilities/LCUtils.m','LiveContainer/LivePlugInSupport/NSExtension+GuestHooks.m']:
    patch(component,'@"com.kdt.livecontainer" stringByAppendingPathExtension:', '@"com.fastlick.gameport.play.host" stringByAppendingPathExtension:')
patch('LiveContainerSwiftUI/Utilities/LCUtils.m','Apps/com.kdt.livecontainer/App.app/Info.plist','Apps/com.fastlick.gameport.play.host/App.app/Info.plist')
model=ui/'Models/LCAppModel.swift'
text=model.read_text()
block=text[text.index('        if uiContainers.isEmpty {',text.index('func runApp(')):text.index('        if let containerFolderName {',text.index('func runApp('))]
assert 'makeLCContainerInfoPlist' in block
patch(model,block,'        gpPrepareContainer()\n')
patch(model,'    @nonobjc func runApp(', '    @nonobjc func gpPrepareContainer() {\n'+block+'    }\n    @nonobjc func runApp(')
patch(ui/'Utilities/Shared.swift','        case gpPlay(String, String)','        case gpPlay(String, String)\n        case gpInstall(URL,String)')
ops=ui/'Views/AppList/LCAppListOperations.swift'
patch(ops,'        case .gpPlay(let path, let identifier):','''        case .gpInstall(let file, let game):
            Task {
                guard !installing, sharedModel.multiLCStatus != 2 else {
                    Library.shared.installed(game,nil,sharedModel)
                    return
                }
                installing=true
                defer {
                    installing=false
                    if Library.shared.importing==game { Library.shared.installed(game,nil,sharedModel) }
                }
                do {try await installIpaFile(file,gpGame:game)}
                catch {showError(error.localizedDescription)}
            }
        case .gpPlay(let path, let identifier):''')
patch(ops,'func installIpaFile(_ url:URL) async throws','func installIpaFile(_ url:URL,gpGame:String?=nil) async throws')
patch(ops,'        var appRelativePath =','''        if let gpGame {
            guard let bid=newAppInfo.bundleIdentifier(), !bid.isEmpty,
                  bid.range(of:"^[a-zA-Z0-9.-]+$",options:.regularExpression) != nil,
                  !bid.contains("..") else {throw "Invalid bundle ID"}
            guard !sharedModel.apps.contains(where:{$0.appInfo.bundleIdentifier()==bid}),
                  !sharedModel.hiddenApps.contains(where:{$0.appInfo.bundleIdentifier()==bid}) else {
                showError("IPA đã có trong kho. Hãy chọn IPA hiện có trong Thiết lập chơi.")
                return
            }
            _ = gpGame
        }
        var appRelativePath =''')
patch(ops,'    }\\n\\n    func startInstallFromUrl()'.replace('\\n','\n'),'''        if let gpGame, signSuccess && !finalNewApp.dontSign {
            Library.shared.installed(gpGame,model,sharedModel)
        }
    }

    func startInstallFromUrl()''')
with (ui/'LiveContainerSwiftUI-Bridging-Header.h').open('a') as bridge:
    bridge.write('\n'+(here/'Archive.h').read_text())
project.write_text(project.read_text().replace('OTHER_LDFLAGS = "-Wl,-U,_OBJC_CLASS_$_RBSTarget";','OTHER_LDFLAGS = "-larchive -Wl,-U,_OBJC_CLASS_$_RBSTarget";'))
assert project.read_text().count('-larchive ')>=2
