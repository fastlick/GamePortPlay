import SwiftUI
import UIKit
import Security
import UniformTypeIdentifiers

struct GPRecord:Codable,Identifiable {
    var id=UUID().uuidString
    let label:String,key:Data,password:String,profile:Data?,team:String,expiry:Date
    var info:GPProfile? {profile.flatMap{try? GPProfile($0)}}
    static func inspect(_ key:Data,_ password:String,_ profile:Data?,_ udid:String,_ label:String)throws->GPRecord {
        guard let leaf=GPLeaf(key,password),let date=GPExpiry(key,password),
              let team=LCUtils.getCertTeamId(withKeyData:key,password:password),!team.isEmpty else {
            throw GPError.invalid("Không đọc được khóa riêng. Kiểm tra P12 và mật khẩu.")
        }
        guard date>Date() else {throw GPError.invalid("Chứng chỉ đã hết hạn.")}
        if let profile {try GPProfile(profile).check(leaf,team,udid)}
        return GPRecord(label:label,key:key,password:password,profile:profile,team:team,expiry:date)
    }
    static var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.fastlick.gameport.play.records.v2."+(Bundle.main.bundleIdentifier ?? "Play")]
    }
    static func load() throws->[GPRecord] {
        var q=query
        q[kSecReturnData as String]=true
        q[kSecMatchLimit as String]=kSecMatchLimitAll
        var result:CFTypeRef?
        let status=SecItemCopyMatching(q as CFDictionary,&result)
        if status==errSecItemNotFound {return []}
        guard status==errSecSuccess,let items=result as? [Data] else {throw GPError.invalid("Không đọc được Keychain.")}
        return try items.map{try PropertyListDecoder().decode(Self.self,from:$0)}
    }
    func save() throws {
        var q=Self.query
        q[kSecAttrAccount as String]=id
        q[kSecValueData as String]=try PropertyListEncoder().encode(self)
        q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(q as CFDictionary,nil)==errSecSuccess else {throw GPError.invalid("Không lưu được bộ chứng chỉ vào Keychain.")}
    }
    func remove() throws {
        var q=Self.query
        q[kSecAttrAccount as String]=id
        guard SecItemDelete(q as CFDictionary)==errSecSuccess else {throw GPError.invalid("Không xóa được bộ chứng chỉ.")}
    }
}

struct GPCertView:View {
    enum Pick:String,Identifiable {case key,profile,config;var id:String {rawValue}}
    @State private var picking:Pick?
    @State private var folderPicker=false
    @State private var folder:URL?
    @State private var names=[String]()
    @State private var key:Data?
    @State private var profile:Data?
    @State private var label=""
    @State private var password=""
    @State private var udid=""
    @State private var message=""
    @State private var summary=""
    @State private var busy=false
    @State private var records=[GPRecord]()
    @State private var active=GPActiveID()
    @State private var external=GPHasIdentity()
    @State private var deleting:GPRecord?
    @State private var deactivate=false
    @EnvironmentObject var model:SharedModel
    @State private var testedID:String?
    @State private var testResult=""
    @State private var target:LCAppModel?
    private var host:String {LCSharedUtils.teamIdentifier() ?? ""}
    var body:some View {
        Form {
            Section("Chẩn đoán JIT-less"){
                LabeledContent("Team ID bản cài",value:host.isEmpty ? "Chưa xác định":host)
                if let url=Bundle.main.url(forResource:"embedded",withExtension:"mobileprovision"),let raw=try? Data(contentsOf:url),let embedded=try? GPProfile(raw){
                    LabeledContent("Hồ sơ bản cài",value:embedded.kind)
                    LabeledContent("Hết hạn",value:embedded.expires.formatted(date:.numeric,time:.omitted))
                }
                if GPDevelopmentHost(){
                    Label("Có get-task-allow",systemImage:"checkmark.circle").foregroundStyle(.green)
                } else {
                    Label("Thiếu get-task-allow",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                    Text("Dùng Play → Chơi trực tiếp cho IPA HTML5, hoặc Play → game → Cấu hình khởi chạy để mở game cài riêng. LiveContainer cần bản ký Apple Development có get-task-allow.")
                }
                if external {
                    Button("Ngừng dùng chứng chỉ ngoài",role:.destructive){deactivate=true}
                }
                Button("Kiểm tra JIT-less"){runTest()}
                    .disabled(!GPDevelopmentHost() || LCSharedUtils.certificatePassword()==nil)
                if !testResult.isEmpty {Text(testResult)}
                NavigationLink("Chẩn đoán chi tiết"){LCJITLessDiagnoseView()}
            }
            if let id=testedID,id==active {
                Section("Ký lại game bằng chứng chỉ đã kiểm tra"){
                    ForEach(model.apps.filter{!$0.appInfo.isHidden && !$0.appInfo.isLocked && !$0.uiIsJITNeeded && !$0.uiDontSign},id:\.self){app in
                        Button(app.appInfo.displayName() ?? "IPA"){target=app}.disabled(app.isAppRunning)
                    }
                    Text("Đóng game trước khi ký lại. Nếu kho trống, nhập IPA gốc ở tab IPA.").font(.footnote)
                }
            }
            Section("Nhập từ Tệp"){
                Button(label.isEmpty ? "1. Chọn .p12 hoặc .pfx":label){choose(.key)}
                SecureField("Mật khẩu P12",text:$password).autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("2. Chọn .mobileprovision"){choose(.profile)}
                Button("Chọn thư mục chứa chứng chỉ",systemImage:"folder"){message="";folder=nil;names=[];folderPicker=true}
                Text("Nếu tệp bị mờ, mở thư mục chứa tệp rồi bấm Mở ở góc trên. Chọn tên tệp ngay trong danh sách này.").font(.caption)
                if let dir=folder {
                    ForEach(names,id:\.self){name in
                        Button(name){
                            let grant=dir.startAccessingSecurityScopedResource()
                            defer {if grant {dir.stopAccessingSecurityScopedResource()}}
                            readFile(dir.appendingPathComponent(name),GPProfile.pickerType(name)=="key" ? .key:.profile)
                        }
                    }
                    Button("Đóng danh sách tệp"){folder=nil;names=[]}
                }
                if let profile,let p=try? GPProfile(profile) {
                    details(p)
                    Button("Bỏ hồ sơ đã chọn"){self.profile=nil}
                }
                TextField("UDID để đối chiếu (tùy chọn)",text:$udid).autocorrectionDisabled().textInputAutocapitalization(.never)
                Button(profile==nil ? "Kiểm tra và lưu P12 riêng":"Kiểm tra và lưu cặp tệp"){store()}.disabled(key==nil)
                if busy {ProgressView()}
                if !message.isEmpty {Text(message).font(.callout)}
            }
            Section("Chứng chỉ trên iPhone"){
                if records.isEmpty {Text(external ? "Đang dùng chứng chỉ từ 2.3.1":"Chưa có bộ chứng chỉ").foregroundStyle(.secondary)}
                ForEach(records){r in
                    VStack(alignment:.leading,spacing:8){
                        Label(r.label,systemImage:active==r.id ? "checkmark.seal.fill":"person.badge.key")
                        if active==r.id {Text("Đang dùng").foregroundStyle(.green)}
                        Text("Team "+r.team+" • Hạn "+r.expiry.formatted(date:.numeric,time:.omitted))
                        if let p=r.info {details(p)}
                        if r.profile != nil {
                            NavigationLink("Ký bản sao GamePort Play"){GPExportView(record:r,device:udid)}
                        }
                        NavigationLink(r.team==host ? "Kiểm tra hồ sơ bản cài":"Hướng dẫn chuyển Team ID"){
                            GPTeamChange(record:r,host:host,udid:udid)
                        }
                        HStack {
                            Button("Dùng để ký IPA"){activate(r)}.disabled(active==r.id || host != r.team)
                            Spacer()
                            Button("Xóa",role:.destructive){deleting=r}
                        }.buttonStyle(.borderless)
                    }
                }
            }
            Section("Kiểm tra cấu hình"){
                Button("Xem thành phần .mobileconfig"){choose(.config)}
                if !summary.isEmpty {Text(summary)}
                Text("Chỉ đọc thông tin, không cài cấu hình. Hồ sơ được đối chiếu cục bộ, chưa xác thực chữ ký CMS hoặc tình trạng thu hồi. Dùng chẩn đoán JIT-less trước khi chơi.").font(.footnote)
                Text("Tệp và mật khẩu được lưu trong Keychain trên máy. Chỉ chạy IPA đáng tin cậy vì ứng dụng khách dùng chung môi trường với trình ký.").font(.footnote)
            }
        }
        .navigationTitle("Certificate Manager").navigationBarTitleDisplayMode(.inline)
        .disabled(busy).navigationBarBackButtonHidden(busy)
        .onAppear{reload()}
        .onDisappear{if picking==nil && !folderPicker {password="";udid=""}}
        .sheet(item:$picking){type in
            GPDocumentPicker(extensions:type == .profile ? ["mobileprovision"] : (type == .key ? ["p12","pfx"]:["mobileconfig"])) {url in
                picking=nil
                if let url {readFile(url,type)}
            }
        }
        .fileImporter(isPresented:$folderPicker,allowedContentTypes:[.folder]){result in
            do {
                let dir=try result.get()
                let grant=dir.startAccessingSecurityScopedResource()
                defer {if grant {dir.stopAccessingSecurityScopedResource()}}
                let files=try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
                names=files.map{$0.lastPathComponent}.filter{GPProfile.pickerType($0) != nil}.sorted()
                folder=dir
                message=names.isEmpty ? "Không thấy P12, PFX hoặc mobileprovision. Hãy giải nén và chọn đúng thư mục chứa tệp.":"Chạm tên tệp bên dưới để nhập."
            } catch {message=error.localizedDescription}
        }
        .confirmationDialog("Ký lại "+(target?.appInfo.displayName() ?? "game")+" và tweak đi kèm?",isPresented:Binding(get:{target != nil},set:{if !$0 {target=nil}}),titleVisibility:.visible){
            if let app=target {Button("Ký lại"){resign(app)}}
        }
        .confirmationDialog("Xóa bộ chứng chỉ và hồ sơ này?",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}}),titleVisibility:.visible){
            if let r=deleting {Button("Xóa",role:.destructive){do {if active==r.id {try clear()};try r.remove();reload();message="Đã xóa."} catch {message=error.localizedDescription}}}
        }
        .confirmationDialog("Dừng ký bằng chứng chỉ ngoài? Chứng chỉ cũ từ 2.3.1 chưa lưu thành bộ sẽ bị xóa.",isPresented:$deactivate,titleVisibility:.visible){
            Button("Tiếp tục",role:.destructive){do{try clear()}catch{message=error.localizedDescription}}
        }
    }
    func details(_ p:GPProfile)->some View {
        VStack(alignment:.leading,spacing:4){
            Text(p.name+" • "+p.kind).bold()
            Text(p.bundle).lineLimit(2)
            Text("Hạn hồ sơ "+p.expires.formatted(date:.numeric,time:.omitted))
            Text(p.enterprise ? "Mọi thiết bị theo hồ sơ":(udid.isEmpty ? "Chưa đối chiếu UDID":(p.includes(udid) ? "Có UDID trong hồ sơ":"Không có UDID trong hồ sơ")))
        }.font(.footnote)
    }
    func choose(_ type:Pick){
        message=""
        picking=type
    }
    func readFile(_ url:URL,_ type:Pick){
        let grant=url.startAccessingSecurityScopedResource()
        defer {if grant {url.stopAccessingSecurityScopedResource()}}
        do {
            let kind=GPProfile.pickerType(url.lastPathComponent)
            guard kind==type.rawValue || (type == .config && url.pathExtension.lowercased()=="mobileconfig") else {
                throw GPError.invalid("Sai loại tệp. Hãy chọn P12/PFX hoặc mobileprovision đúng mục. Nếu là ZIP, giải nén trước.")
            }
            let attrs=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard attrs.isRegularFile==true,attrs.isSymbolicLink != true else {throw GPError.invalid("Vui lòng chọn tệp gốc.")}
            let file=try FileHandle(forReadingFrom:url)
            defer {try? file.close()}
            let d=try file.read(upToCount:4194305) ?? Data()
            guard !d.isEmpty,d.count<=4194304 else {throw GPError.invalid("Tệp trống hoặc quá 4 MiB.")}
            switch type {
            case .key:key=d;label=url.lastPathComponent;password=""
            case .profile:_=try GPProfile(d);profile=d
            case .config:summary=try GPProfile.overview(d)
            }
            message="Đã đọc "+url.lastPathComponent
        }catch {
            message=error.localizedDescription+" Nếu tệp ở iCloud, hãy tải về Trên iPhone rồi thử lại."
            if type == .config {summary=message}
        }
    }
    func store(){
        guard let key else {return}
        let pass=password, data=profile, id=udid, title=label
        password="";busy=true
        Task {
            defer {busy=false}
            do {
                let r=try await Task.detached(priority:.userInitiated){try GPRecord.inspect(key,pass,data,id,title)}.value
                try r.save()
                self.key=nil;profile=nil;label=""
                reload()
                message=r.team==host ? "Đã lưu. Chọn Dùng để ký IPA bên dưới.":"Đã lưu. Khác Team ID. Chọn Ký bản sao GamePort Play."
            } catch {message=error.localizedDescription}
        }
    }
    func activate(_ r:GPRecord){
        busy=true
        let id=udid
        Task {
            defer {busy=false}
            do {
                try await Task.detached(priority:.userInitiated){
                    _=try GPRecord.inspect(r.key,r.password,r.profile,id,r.label)
                    guard GPStoreIdentity(r.id,r.key,r.password)==0 else {throw GPError.invalid("Không kích hoạt được. Kiểm tra Team ID và quyền Keychain.")}
                }.value
                update()
                message=GPDevelopmentHost() ? "Đã chọn. Hãy kiểm tra JIT-less.":"Đã chọn. Vẫn cần ký lại GamePort Play."
            }catch {message=error.localizedDescription}
        }
    }
    func runTest(){
        let id=GPActiveID()
        busy=true
        testedID=nil
        testResult="Đang kiểm tra chữ ký thư viện thử…"
        DispatchQueue.global(qos:.userInitiated).async {
            LCUtils.validateJITLessSetup { ok,error in
                DispatchQueue.main.async {
                    busy=false
                    guard id==GPActiveID() else {testResult="Chứng chỉ đã đổi. Hãy kiểm tra lại.";return}
                    if ok {testedID=id;testResult="Kiểm tra JIT-less đạt. Khả năng chạy còn phụ thuộc từng game."}
                    else {testResult=error?.localizedDescription ?? "Không đạt. Mở Chẩn đoán chi tiết."}
                }
            }
        }
    }
    func resign(_ app:LCAppModel){
        guard let id=testedID,id==GPActiveID(),GPDevelopmentHost(),!app.isAppRunning,
              !app.appInfo.isHidden,!app.appInfo.isLocked,!app.uiDontSign,!app.uiIsJITNeeded,
              model.apps.contains(where:{$0===app}) else {testResult="Kiểm tra lại game và chứng chỉ trước khi ký.";return}
        busy=true
        testResult="Đang ký lại…"
        Task {
            defer {busy=false}
            do {try await app.forceResign();testResult="Đã yêu cầu ký lại "+(app.appInfo.displayName() ?? "IPA")+". Mở game để kiểm tra."}
            catch {testResult=error.localizedDescription}
        }
    }
    func clear()throws {
        guard GPRemoveIdentity() else {throw GPError.invalid("Không xóa được chứng chỉ đang dùng.")}
        update()
    }
    func reload(){
        active=GPActiveID();external=GPHasIdentity()
        do {records=try GPRecord.load()} catch {message=error.localizedDescription}
    }
    func update(){
        testedID=nil;testResult=""
        reload()
        LCUtils.appGroupUserDefault.set(Date(),forKey:"LCCertificateUpdateDate")
        UserDefaults.standard.set(LCSharedUtils.appGroupID(),forKey:"LCAppGroupID")
        NotificationCenter.default.post(name:Notification.Name("GPIdentityChanged"),object:nil)
    }
}

struct GPTeamChange:View {
    let record:GPRecord
    let host:String
    let udid:String
    private let bundleID=Bundle.main.bundleIdentifier ?? ""
    private var installed:GPProfile? {
        guard let u=Bundle.main.url(forResource:"embedded",withExtension:"mobileprovision"),
              let data=try? Data(contentsOf:u) else {return nil}
        return try? GPProfile(data)
    }
    var body:some View {
        List {
            Section("Đối chiếu trước khi ký"){
                LabeledContent("Team bản cài",value:host.isEmpty ? "Không rõ":host)
                LabeledContent("Team chứng chỉ",value:record.team)
                Text(bundleID).textSelection(.enabled)
                if record.expiry<=Date(){Text("Chứng chỉ hết hạn.").foregroundStyle(.red)}
                if let p=record.info {
                    Text(p.name+" • "+p.kind)
                    let warnings=p.issues(bundleID:bundleID,udid:udid)
                    if warnings.isEmpty {Text("Hồ sơ khớp Bundle ID và UDID đã nhập.").foregroundStyle(.green)}
                    ForEach(warnings,id:\.self){warning in Text(warning).foregroundStyle(.orange)}
                } else {Text("Nhập lại cả P12 và mobileprovision để đối chiếu hồ sơ.")}
                if let p=installed,let leaf=GPLeaf(record.key,record.password){
                    Text(p.leaves.contains(leaf) ? "Hồ sơ bản cài có liệt kê chứng chỉ này.":"Hồ sơ bản cài không liệt kê chứng chỉ này.")
                } else {Text("Không đọc được hồ sơ nhúng của bản cài.")}
                Text("Đối chiếu thông tin hồ sơ không xác nhận chữ ký thực tế hay tình trạng thu hồi.").font(.caption)
            }
            if host != record.team || !GPDevelopmentHost(){
                Section("Chuyển sang Team "+record.team){
                    Text("1. Sao lưu save và Data ra ngoài ứng dụng. Giữ bản gốc P12 và hồ sơ. Đổi Team có thể làm mất quyền truy cập Keychain và dữ liệu cũ.")
                    Text("2. Chọn Ký bản sao GamePort Play hoặc ký ngoài ứng dụng bằng Apple Development của Team đích. Dùng hồ sơ cho đúng thiết bị, App ID và từng extension. Giữ get-task-allow do hồ sơ cho phép.")
                    Text("3. Cài bản mới. Kiểm tra Team ID, nhập lại cặp tệp và chọn Dùng để ký IPA.")
                    Text("4. Chạy Kiểm tra JIT-less. Khi đạt, ký lại từng game còn trong kho hoặc nhập lại IPA gốc.")
                }
            }
        }.navigationTitle("Chuyển Team ID").navigationBarTitleDisplayMode(.inline)
    }
}

private struct GPDocumentPicker:UIViewControllerRepresentable {
    let extensions:[String]
    let finish:(URL?)->Void
    func makeCoordinator()->Delegate {Delegate(finish)}
    func makeUIViewController(context:Context)->UIDocumentPickerViewController {
        let types=extensions.compactMap{UTType(filenameExtension:$0)}+[UTType.data,UTType.item]
        let picker=UIDocumentPickerViewController(forOpeningContentTypes:types,asCopy:true)
        picker.allowsMultipleSelection=false
        picker.delegate=context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController:UIDocumentPickerViewController,context:Context){}
    final class Delegate:NSObject,UIDocumentPickerDelegate {
        let finish:(URL?)->Void
        init(_ finish:@escaping(URL?)->Void){self.finish=finish}
        func documentPickerWasCancelled(_ controller:UIDocumentPickerViewController){finish(nil)}
        func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]){
            let url=urls.first
            finish(url)
            if let url,url.standardizedFileURL.path.hasPrefix(FileManager.default.temporaryDirectory.standardizedFileURL.path+"/"),
               (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true {
                try? FileManager.default.removeItem(at:url)
            }
        }
    }
}
