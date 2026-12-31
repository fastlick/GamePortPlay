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
