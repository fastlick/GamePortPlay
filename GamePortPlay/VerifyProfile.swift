import Foundation
@main struct VerifyProfile {
 static func main() throws {
    precondition(GPProfile.pickerType("A.P12")=="key" && GPProfile.pickerType("B.pfx")=="key")
    precondition(GPProfile.pickerType("Hồ sơ.MOBILEPROVISION")=="profile" && GPProfile.pickerType("test.mobileprovision.txt")=="profile")
    precondition(GPProfile.pickerType("A.mobileconfig")==nil && GPProfile.pickerType("B.mobileprovision.zip")==nil)
    print("PASS certificate picker file classification")
    let cert=Data([0,1,2])
    let plist:[String:Any]=["TeamIdentifier":["TEAM"],"ExpirationDate":Date.distantFuture,"Entitlements":["application-identifier":"TEAM.*","get-task-allow":true] as [String:Any],"ProvisionedDevices":["ABC-123"],"DeveloperCertificates":[cert]]
    func make(_ extra:[String:Any])throws->GPProfile {
        let xml=try PropertyListSerialization.data(fromPropertyList:plist.merging(extra){_,b in b},format:.xml,options:0)
        return try GPProfile(Data([0,1])+xml+Data([0,1]))
    }
    let p=try make([:])
    try p.check(cert,"TEAM","abc-123")
    precondition(p.kind=="Development")
    precondition((try? p.check(Data([1]),"TEAM",""))==nil)
    precondition((try? p.check(cert,"OTHER",""))==nil)
    precondition((try? p.check(cert,"TEAM","no"))==nil)
    precondition(p.covers("com.fastlick.play") && !p.covers(""))
    precondition(p.issues(bundleID:"com.fastlick.play",udid:"abc-123").isEmpty)
    let scoped=try make(["Entitlements":["application-identifier":"TEAM.com.fastlick.*"]])
    precondition(scoped.covers("com.fastlick.play") && !scoped.covers("com.fastlick2.play"))
    let exact=try make(["Entitlements":["application-identifier":"TEAM.com.fastlick.play"]])
    precondition(exact.covers("com.fastlick.play") && !exact.covers("com.fastlick.play.extra"))
    precondition(!p.issues(bundleID:"com.fastlick.play",udid:"other").isEmpty)
    let next=try p.exportID(current:"com.old",requested:p.suggestion,udid:"ABC-123")
    precondition(next=="com.fastlick.gameport.play.tteam")
    precondition((try? p.exportID(current:"com.old",requested:"COM.OLD",udid:"ABC-123"))==nil)
    precondition((try? p.exportID(current:"com.old",requested:"invalid/path",udid:"ABC-123"))==nil)
    precondition((try? p.exportID(current:"com.old",requested:"com.test",udid:""))==nil)
    precondition((try? exact.exportID(current:"com.old",requested:"com.other",udid:"ABC-123"))==nil)
    let expired=try make(["ExpirationDate":Date.distantPast])
    precondition((try? expired.check(cert,"TEAM",""))==nil)
    let adHoc=try make(["Entitlements":["application-identifier":"TEAM.*"]])
    precondition(adHoc.kind=="Ad Hoc")
    let enterprise=try make(["ProvisionsAllDevices":true])
    precondition(enterprise.kind=="Enterprise")
    precondition((try? GPProfile(Data()))==nil)
    if CommandLine.arguments.count==2 {
        let config=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
        print(try GPProfile.overview(config))
        precondition((try? GPProfile(config))==nil)
    }
    print("PASS profile metadata, certificate matching, expiry, team, device and type")
 }
}
