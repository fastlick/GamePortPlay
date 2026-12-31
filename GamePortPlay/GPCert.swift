import SwiftUI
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
    enum Pick {case key,profile,config}
    @State private var picking=false
    @State private var kind=Pick.key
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
    private var host:String {LCSharedUtils.teamIdentifier() ?? ""}
    var body:some View {
        Form {
            Section("Chẩn đoán JIT-less"){
                LabeledContent("Team ID bản cài",value:host.isEmpty ? "Chưa xác định":host)
                if GPDevelopmentHost(){
                    Label("Có get-task-allow",systemImage:"checkmark.circle").foregroundStyle(.green)
                } else {
                    Label("Thiếu get-task-allow",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                    Text("Ký lại GamePort Play với Apple Development và hồ sơ development cho máy này. Nhập tệp ở đây không đổi chữ ký bản cài.")
                }
                if external {
                    Button("Ngừng dùng chứng chỉ ngoài",role:.destructive){deactivate=true}
                }
                NavigationLink("Chẩn đoán chi tiết"){LCJITLessDiagnoseView()}
            }
            Section("Nhập từ Tệp"){
                Button(label.isEmpty ? "1. Chọn .p12 hoặc .pfx":label){choose(.key)}
                SecureField("Mật khẩu P12",text:$password).autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("2. Chọn .mobileprovision"){choose(.profile)}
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
                        if r.team != host {Text("Khác Team ID bản cài. Chỉ lưu để đối chiếu.").foregroundStyle(.orange)}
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
        .onDisappear{password="";udid=""}
        .fileImporter(isPresented:$picking,allowedContentTypes:[.item]){result in
            guard case .success(let url)=result else {return}
            let grant=url.startAccessingSecurityScopedResource()
            defer {if grant {url.stopAccessingSecurityScopedResource()}}
            do {
                let suffix=url.pathExtension.lowercased()
                let f=try FileHandle(forReadingFrom:url)
                defer {try? f.close()}
                guard let d=try f.read(upToCount:4194305),d.count<=4194304,!d.isEmpty else {throw GPError.invalid("Tệp trống hoặc quá 4 MiB.")}
                switch kind {
                case .key where ["p12","pfx"].contains(suffix):key=d;label=url.lastPathComponent
                case .profile where suffix=="mobileprovision":_=try GPProfile(d);profile=d
                case .config where suffix=="mobileconfig":summary=try GPProfile.overview(d)
                default:throw GPError.invalid("Sai loại tệp. .mobileconfig không phải .mobileprovision.")
                }
            } catch {message=error.localizedDescription}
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
        kind=type
        if type == .key {key=nil;label="";password=""}
        if type == .profile {profile=nil}
        if type == .config {summary=""}
        picking=true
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
                message=r.team==host ? "Đã lưu. Chọn Dùng để ký IPA bên dưới.":"Đã lưu. Khác Team ID nên không thể kích hoạt trên bản cài này."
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
    func clear()throws {
        guard GPRemoveIdentity() else {throw GPError.invalid("Không xóa được chứng chỉ đang dùng.")}
        update()
    }
    func reload(){
        active=GPActiveID();external=GPHasIdentity()
        do {records=try GPRecord.load()} catch {message=error.localizedDescription}
    }
    func update(){
        reload()
        LCUtils.appGroupUserDefault.set(Date(),forKey:"LCCertificateUpdateDate")
        UserDefaults.standard.set(LCSharedUtils.appGroupID(),forKey:"LCAppGroupID")
        NotificationCenter.default.post(name:Notification.Name("GPIdentityChanged"),object:nil)
    }
}
