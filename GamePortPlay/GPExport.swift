import Foundation
import SwiftUI
import LocalAuthentication

enum GPExport {
    static func build(_ record:GPRecord,_ requested:String,_ device:String,_ extensions:Bool)throws->URL {
        let fm=FileManager.default
        guard let bytes=record.profile,let profile=record.info,let current=Bundle.main.bundleIdentifier else {
            throw GPError.invalid("Cần cặp tệp P12 và mobileprovision.")
        }
        let id=try profile.exportID(current:current,requested:requested,udid:device)
        let verified=try GPRecord.inspect(record.key,record.password,bytes,device,record.label)
        let fields=try GPProfile.read(bytes)
        guard let allowed=fields["Entitlements"] as? [String:Any],
              allowed["com.apple.developer.team-identifier"] as? String == verified.team,
              let prefix=profile.bundle.split(separator:".").first,
              let prefixes=fields["ApplicationIdentifierPrefix"] as? [String],prefixes.contains(String(prefix)) else {
            throw GPError.invalid("Hồ sơ thiếu Team ID hoặc App ID Prefix hợp lệ.")
        }
        let work=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let payload=work.appendingPathComponent("Payload",isDirectory:true)
        try fm.createDirectory(at:payload,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:work)}
        let app=payload.appendingPathComponent("LiveContainer.app",isDirectory:true)
        try fm.copyItem(at:Bundle.main.bundleURL,to:app)
        func writable(_ u:URL)throws {
            let a=try fm.attributesOfItem(atPath:u.path)
            guard let kind=a[.type] as? FileAttributeType,kind == .typeRegular || kind == .typeDirectory else {
                throw GPError.invalid("Không hỗ trợ liên kết trong bản cài.")
            }
            let mode=(a[.posixPermissions] as? NSNumber)?.intValue ?? 0
            try fm.setAttributes([.posixPermissions:mode | (kind == .typeDirectory ? 0o700:0o600)],ofItemAtPath:u.path)
        }
        try writable(app)
        guard let files=fm.enumerator(at:app,includingPropertiesForKeys:nil) else {throw GPError.invalid("Không đọc được bản sao.")}
        var stale=[URL]()
        for case let u as URL in files {
            try writable(u)
            if ["_CodeSignature","embedded.mobileprovision","SC_Info","StoreKit","iTunesMetadata.plist"].contains(u.lastPathComponent){stale.append(u)}
        }
        for u in stale.reversed(){try fm.removeItem(at:u)}
        var rights=[String:Data]()
        func prepare(_ u:URL,_ name:String,main:Bool)throws {
            guard profile.covers(name) else {throw GPError.invalid("Hồ sơ không bao phủ "+name+". Tắt Giữ tiện ích hoặc dùng hồ sơ phù hợp.")}
            let info=u.appendingPathComponent("Info.plist")
            guard var plist=try PropertyListSerialization.propertyList(from:Data(contentsOf:info),format:nil) as? [String:Any] else {throw GPError.invalid("Thiếu Info.plist")}
            plist["CFBundleIdentifier"]=name
            if main {plist["CFBundleDisplayName"]="GamePort Play "+String(record.team.suffix(4))}
            try PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0).write(to:info,options:.atomic)
            try bytes.write(to:u.appendingPathComponent("embedded.mobileprovision"),options:.atomic)
            let appID=String(prefix)+"."+name
            var ent:[String:Any]=["application-identifier":appID,"com.apple.developer.team-identifier":verified.team,"get-task-allow":true]
            if let keys=allowed["keychain-access-groups"] as? [String],keys.contains(appID) || keys.contains(String(prefix)+".*"){
                ent["keychain-access-groups"]=[appID]
            }
            rights[name]=try PropertyListSerialization.data(fromPropertyList:ent,format:.xml,options:0)
        }
        try prepare(app,id,main:true)
        let plugins=app.appendingPathComponent("PlugIns")
        if fm.fileExists(atPath:plugins.path) {
            if extensions {
                for plugin in try fm.contentsOfDirectory(at:plugins,includingPropertiesForKeys:nil) where plugin.pathExtension=="appex" {
                    try prepare(plugin,id+"."+plugin.deletingPathExtension().lastPathComponent,main:false)
                }
            } else {try fm.removeItem(at:plugins)}
        }
        if let failure=GPSealCopy(app,record.key,record.password,rights) {throw GPError.invalid(failure)}
        let output=fm.temporaryDirectory.appendingPathComponent("GamePort-Play-2.8.0-"+UUID().uuidString+".ipa")
        guard GPPackCopy(work,output) else {
            try? fm.removeItem(at:output)
            throw GPError.invalid("Không thể đóng gói IPA.")
        }
        return output
    }
}

struct GPExportView:View {
    let record:GPRecord
    @State private var device:String
    @State private var identifier:String
    @State private var plugins:Bool
    @State private var busy=false
    @State private var status=""
    @State private var output:URL?
    @State private var installing=false
    init(record:GPRecord,device:String){
        self.record=record
        _device=State(initialValue:device)
        _identifier=State(initialValue:record.info?.suggestion ?? "")
        _plugins=State(initialValue:record.info?.bundle.hasSuffix("*") == true)
    }
    var body:some View {
        Form {
            Section("Bản cài riêng"){
                LabeledContent("Team đích",value:record.team)
                Text(record.label)
                TextField("Bundle ID mới",text:$identifier).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("UDID của iPhone",text:$device).textInputAutocapitalization(.never).autocorrectionDisabled()
                Toggle("Giữ tiện ích",isOn:$plugins)
                Text("Cần hồ sơ Development bao phủ Bundle ID mới và UDID. Giữ tiện ích yêu cầu cùng hồ sơ bao phủ mọi extension. Nếu tắt, tính năng chia sẻ và đa nhiệm có thể bị thiếu.").font(.footnote)
            }.disabled(busy || output != nil)
            Section {
                if busy {ProgressView("Đang kiểm tra và ký…")}
                else if let output {
                    Button("Cài qua HTTPS"){installing=true}.sheet(isPresented:$installing){NavigationStack{GPInstallView(file:output,bundle:identifier.trimmingCharacters(in:.whitespacesAndNewlines))}}
                    ShareLink(item:output){Label("Lưu IPA vào Tệp",systemImage:"square.and.arrow.up")}
                    Button("Xóa bản xuất tạm",role:.destructive){cleanup()}
                } else {
                    Button("Xác nhận và ký bản sao"){sign()}
                }
                if !status.isEmpty {Text(status)}
                Text("Chỉ ký bản sao ứng dụng này. Không sao chép game, save, P12 hoặc mật khẩu. IPA chứa hồ sơ và có thể chứa UDID. Giữ tệp riêng tư.").font(.footnote)
            }
            Section("Sau khi xuất"){
                Text("Cài IPA bằng công cụ hỗ trợ giữ chữ ký. Không xóa bản cũ. Mở bản mới, nhập lại chứng chỉ cùng Team, chọn Dùng để ký IPA và chạy Kiểm tra JIT-less. Không bảo đảm mọi thiết bị cho phép ký hoặc cài.")
            }
        }.navigationTitle("Ký bản sao").navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .onDisappear{if !busy && !installing {cleanup()}}
    }
    func cleanup(){
        if let output {try? FileManager.default.removeItem(at:output)}
        output=nil;status=""
    }
    func sign(){
        busy=true;status=""
        let id=identifier,udid=device,keep=plugins,r=record
        Task {
            defer {busy=false}
            do {
                let context=LAContext()
                guard try await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Ký bản sao GamePort Play bằng chứng chỉ đã chọn") else {throw GPError.invalid("Chưa xác thực.")}
                output=try await Task.detached(priority:.userInitiated){try GPExport.build(r,id,udid,keep)}.value
                status="Đã tạo IPA. Hãy lưu trước khi rời trang. iOS sẽ kiểm tra khi cài."
            } catch {status=error.localizedDescription}
        }
    }
}
