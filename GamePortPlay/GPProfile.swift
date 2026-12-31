import Foundation

struct GPProfile {
    let name:String, team:String, bundle:String, expires:Date
    let devices:[String], enterprise:Bool, development:Bool
    let leaves:[Data]
    var kind:String {
        if enterprise {return "Enterprise"}
        if !devices.isEmpty {return development ? "Development":"Ad Hoc"}
        return "Distribution • không có danh sách thiết bị"
    }
    static func read(_ data:Data)throws->[String:Any] {
        let error=GPError.invalid("Không đọc được cấu hình XML. Chọn đúng tệp từ nhà cung cấp.")
        guard data.count<=4194304,let start=data.range(of:Data("<plist".utf8)),
              let end=data.range(of:Data("</plist>".utf8),in:start.upperBound..<data.endIndex),
              let obj=try? PropertyListSerialization.propertyList(from:data[start.lowerBound..<end.upperBound],format:nil) as? [String:Any] else {throw error}
        return obj
    }
    init(_ data:Data)throws {
        let p=try Self.read(data)
        guard let team=(p["TeamIdentifier"] as? [String])?.first,!team.isEmpty,
              let date=p["ExpirationDate"] as? Date,let ent=p["Entitlements"] as? [String:Any],
              let bundle=ent["application-identifier"] as? String,
              let leaves=p["DeveloperCertificates"] as? [Data],!leaves.isEmpty else {throw GPError.invalid("Thiếu trường của hồ sơ cấp phép iOS.")}
        self.team=team;expires=date;self.bundle=bundle;self.leaves=leaves
        name=p["Name"] as? String ?? "iOS"
        devices=p["ProvisionedDevices"] as? [String] ?? []
        enterprise=p["ProvisionsAllDevices"] as? Bool ?? false
        development=ent["get-task-allow"] as? Bool ?? false
    }
    func includes(_ udid:String)->Bool {
        let normalized=udid.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
        return !normalized.isEmpty && devices.contains{$0.uppercased()==normalized}
    }
    func check(_ leaf:Data,_ teamID:String?,_ udid:String)throws {
        guard leaves.contains(leaf),teamID==team else {throw GPError.invalid("Chứng chỉ và hồ sơ không cùng cặp hoặc khác Team ID.")}
        guard expires>Date() else {throw GPError.invalid("Hồ sơ đã hết hạn.")}
        if !udid.isEmpty && !enterprise && !includes(udid) {throw GPError.invalid("UDID không có trong danh sách thiết bị của hồ sơ.")}
    }
    static func overview(_ data:Data)throws->String {
        let obj=try read(data)
        guard let list=obj["PayloadContent"] as? [[String:Any]] else {throw GPError.invalid("Không đọc được danh sách thành phần.")}
        let labels=["com.apple.dnsSettings.managed":"DNS","com.apple.webClip.managed":"Web Clip","com.apple.applicationaccess":"Hạn chế ứng dụng"]
        return list.map{labels[$0["PayloadType"] as? String ?? ""] ?? "Thành phần khác"}.joined(separator:" • ")
    }
}

extension GPProfile {
    func covers(_ bundleID:String)->Bool {
        guard let dot=bundle.firstIndex(of:"."),!bundleID.isEmpty else {return false}
        let pattern=String(bundle[bundle.index(after:dot)...])
        if pattern=="*" {return true}
        if pattern.hasSuffix(".*") {
            let prefix=String(pattern.dropLast())
            return bundleID.hasPrefix(prefix) && bundleID.count>prefix.count
        }
        return pattern==bundleID
    }
    func issues(bundleID:String,udid:String,now:Date=Date())->[String] {
        var notes=[String]()
        if expires<=now {notes.append("Hồ sơ đã hết hạn.")}
        if enterprise || !development || devices.isEmpty {notes.append("Cần hồ sơ Apple Development có get-task-allow và danh sách thiết bị.")}
        if !covers(bundleID){notes.append("Hồ sơ không bao phủ Bundle ID này. Chọn đúng App ID khi ký.")}
        if !devices.isEmpty {
            if udid.isEmpty {notes.append("Chưa đối chiếu UDID.")}
            else if !includes(udid){notes.append("UDID không có trong hồ sơ.")}
        }
        return notes
    }
}

extension GPProfile {
    func exportID(current:String,requested:String,udid:String)throws->String {
        let value=requested.trimmingCharacters(in:.whitespacesAndNewlines)
        let labels=value.components(separatedBy:".")
        guard value.utf8.count<=180,labels.count>=2,labels.allSatisfy({part in
            !part.isEmpty && part.utf8.allSatisfy{ (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0==45 }
        }) else {throw GPError.invalid("Bundle ID không hợp lệ.")}
        guard value.lowercased() != current.lowercased() else {throw GPError.invalid("Chọn Bundle ID khác bản đang chạy để giữ dữ liệu cũ.")}
        let errors=issues(bundleID:value,udid:udid)
        guard errors.isEmpty else {throw GPError.invalid(errors.joined(separator:" "))}
        return value
    }
    var suggestion:String {
        let pattern=String(bundle.drop(while:{$0 != "."}).dropFirst())
        if pattern=="*" {return "com.fastlick.gameport.play.t"+team.lowercased()}
        if pattern.hasSuffix(".*"){return String(pattern.dropLast())+"gp"+team.lowercased()}
        return pattern
    }
}

extension GPProfile {
    static func pickerType(_ filename:String)->String? {
        let lower=filename.lowercased()
        if lower.hasSuffix(".p12") || lower.hasSuffix(".pfx"){return "key"}
        if lower.hasSuffix(".mobileprovision") || lower.hasSuffix(".mobileprovision.txt"){return "profile"}
        return nil
    }
}
