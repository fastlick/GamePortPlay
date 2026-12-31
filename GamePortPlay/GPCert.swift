import SwiftUI
import UniformTypeIdentifiers

struct GPCertView:View {
    @State private var picker=false
    @State private var password=""
    @State private var selected:Data?
    @State private var filename=""
    @State private var status=""
    @State private var busy=false
    @State private var deleting=false
    @State private var external=GPHasIdentity()
    @State private var installed=LCSharedUtils.certificatePassword() != nil
    var body: some View {
        Form {
            Section("Chữ ký GamePort Play"){
                LabeledContent("Team ID",value:LCSharedUtils.teamIdentifier() ?? "Không xác định")
                if GPDevelopmentHost(){
                    Label("Có quyền get-task-allow",systemImage:"checkmark.circle").foregroundStyle(.green)
                } else {
                    Label("Thiếu quyền get-task-allow",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                    Text("Ký lại GamePort Play bằng Apple Development và hồ sơ development cho iPhone này, sau đó cài lại. Nhập P12 không đổi chữ ký ứng dụng đang chạy.")
                }
            }
            Section("Chứng chỉ ký IPA trong LiveContainer"){
                Text(external ? "Đang dùng chứng chỉ ngoài trên máy này" : (installed ? "Đang dùng cấu hình LiveContainer" : "Chưa nhập chứng chỉ"))
                Button("Chọn .p12 hoặc .pfx từ Tệp",systemImage:"folder"){picker=true}
                if let bytes=selected {
                    Text(filename).font(.caption)
                    SecureField("Mật khẩu chứng chỉ",text:$password).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(external ? "Kiểm tra và thay chứng chỉ ngoài":"Kiểm tra và nhập"){
                        let pass=password
                        password=""
                        busy=true
                        status=""
                        Task {
                            let code=await Task.detached(priority:.userInitiated){GPStoreIdentity(bytes,pass)}.value
                            busy=false
                            switch code {
                            case 0:
                                selected=nil
                                external=true
                                update()
                                status=GPDevelopmentHost() ? "Đã lưu. Kiểm tra JIT-less trong Cài đặt trước khi chơi." : "Đã lưu. Vẫn cần ký lại GamePort Play."
                            case 1: status="Không đọc được khóa riêng. Kiểm tra tệp hoặc mật khẩu."
                            case 2: status="Team ID không khớp với chữ ký GamePort Play. Hãy dùng đúng chứng chỉ đã ký ứng dụng."
                            case 3: status="Chứng chỉ đã hết hạn."
                            default: status="Không lưu được vào Keychain. Kiểm tra chữ ký và quyền Keychain của bản cài."
                            }
                        }
                    }
                }
                if busy {ProgressView("Đang kiểm tra…")}
                if !status.isEmpty {Text(status).font(.callout)}
                if external {
                    Button("Xóa chứng chỉ ngoài",role:.destructive){deleting=true}
                }
            }.disabled(busy)
            Section {
                Text("Dùng chứng chỉ Apple Development của bạn có khóa riêng, cùng Team ID với bản cài. Tệp .cer hoặc .mobileprovision riêng lẻ không đủ để ký.")
                Text("Chứng chỉ ngoài và mật khẩu được lưu trong Keychain của thiết bị. Chỉ chạy IPA đáng tin cậy vì các ứng dụng khách dùng chung môi trường của trình chạy.")
            }.font(.footnote)
        }
        .navigationTitle("Chứng chỉ ngoài")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .fileImporter(isPresented:$picker,allowedContentTypes:[.item]) {result in
            guard case .success(let url)=result else {return}
            selected=nil
            password=""
            status=""
            guard ["p12","pfx"].contains(url.pathExtension.lowercased()) else {status="Vui lòng chọn .p12 hoặc .pfx.";return}
            let granted=url.startAccessingSecurityScopedResource()
            defer {if granted {url.stopAccessingSecurityScopedResource()}}
            do {
                let file=try FileHandle(forReadingFrom:url)
                defer {try? file.close()}
                guard let d=try file.read(upToCount:2097153),!d.isEmpty,d.count<=2097152 else {
                    status="Tệp trống hoặc vượt quá 2 MB.";return
                }
                filename=url.lastPathComponent
                selected=d
            } catch {status="Không đọc được tệp. Hãy tải về iPhone rồi chọn lại."}
        }
        .confirmationDialog("Xóa chứng chỉ ngoài và quay lại cấu hình LiveContainer trước đây?",isPresented:$deleting,titleVisibility:.visible){
            Button("Xóa",role:.destructive){
                guard GPRemoveIdentity() else {status="Không xóa được chứng chỉ.";return}
                external=false
                password=""
                selected=nil
                update()
                status="Đã xóa chứng chỉ ngoài."
            }
        }
        .onDisappear{password="";selected=nil}
    }
    private func update(){
        installed=LCSharedUtils.certificatePassword() != nil
        LCUtils.appGroupUserDefault.set(Date(),forKey:"LCCertificateUpdateDate")
        UserDefaults.standard.set(LCSharedUtils.appGroupID(),forKey:"LCAppGroupID")
        NotificationCenter.default.post(name:Notification.Name("GPIdentityChanged"),object:nil)
    }
}
