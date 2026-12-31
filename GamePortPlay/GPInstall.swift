import SwiftUI
import CryptoKit

private final class GPNoRedirect:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){completionHandler(nil)}
}
struct GPInstallView:View {
    let file:URL
    let bundle:String
    @State private var address=""
    @State private var token=""
    @State private var info=""
    @State private var confirm=false
    @State private var busy=false
    @State private var remote:[URL]=[]
    @State private var install:URL?
    private var base:URL? {
        guard let u=URL(string:address),u.scheme=="https",u.host != nil,u.user==nil,u.password==nil,u.query==nil,u.fragment==nil else {return nil}
        return u
    }
    var body:some View {
        Form {
            Section("Máy chủ riêng"){
                TextField("https://máy-chủ/thư-mục/",text:$address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                SecureField("Bearer token để ghi và xóa",text:$token)
                Text("Cần HTTPS hỗ trợ PUT, DELETE và GET bằng đường dẫn ngẫu nhiên không cần đăng nhập. Nên đặt tự xóa sau vài phút. Không dùng kho công khai.").font(.footnote)
            }.disabled(!remote.isEmpty || busy)
            Section {
                Button("Tải lên và yêu cầu cài"){confirm=true}.disabled(base==nil || token.isEmpty || busy || !remote.isEmpty)
                if let install {Button("Yêu cầu iOS cài lại"){request(install)}}
                if !remote.isEmpty {Button("Xóa bản trên máy chủ",role:.destructive){run(true)}.disabled(busy)}
                if busy {ProgressView()}
                Text(info)
                Text("Chỉ xóa sau khi cài xong. iOS quyết định có cho cài hay không. Nếu rời trang, cần quản lý tệp trực tiếp trên máy chủ.").font(.caption)
            }
        }.navigationTitle("Cài qua HTTPS").navigationBarBackButtonHidden(busy)
        .confirmationDialog("Gửi IPA chứa hồ sơ và có thể có UDID tới "+(base?.host ?? "")+"? Ai có đường dẫn cũng có thể tải.",isPresented:$confirm,titleVisibility:.visible){
            Button("Tôi quản lý máy chủ này và đồng ý"){run(false)}
        }
    }
    func request(_ url:URL){
        UIApplication.shared.open(url,options:[:]){ok in
            info=ok ? "Đã chuyển yêu cầu cho iOS. Kiểm tra màn hình chính.":"iOS từ chối mở yêu cầu. Hãy lưu IPA vào Tệp."
        }
    }
    func run(_ remove:Bool){
        guard let base else {return}
        busy=true
        Task {
            let session=URLSession(configuration:.ephemeral,delegate:GPNoRedirect(),delegateQueue:nil)
            defer {busy=false;session.invalidateAndCancel()}
            do {
                if !remove {
                    let name=UUID().uuidString
                    let ipa=base.appendingPathComponent(name+".ipa")
                    let manifest=base.appendingPathComponent(name+".plist")
                    let item:[String:Any]=["assets":[["kind":"software-package","url":ipa.absoluteString]],"metadata":["bundle-identifier":bundle,"bundle-version":Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "270","kind":"software","title":"GamePort Play"]]
                    let plist=try PropertyListSerialization.data(fromPropertyList:["items":[item]],format:.xml,options:0)
                    let bytes=try Data(contentsOf:file,options:.mappedIfSafe)
                    for (url,data) in [(ipa,bytes),(manifest,plist)] {
                        var req=URLRequest(url:url)
                        req.httpMethod="PUT"
                        req.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
                        req.setValue("*",forHTTPHeaderField:"If-None-Match")
                        req.setValue(url==ipa ? "application/octet-stream":"application/xml",forHTTPHeaderField:"Content-Type")
                        let (_,response)=try await session.upload(for:req,from:data)
                        guard (200...299).contains((response as? HTTPURLResponse)?.statusCode ?? 0) else {throw GPError.invalid("Máy chủ từ chối tải lên.")}
                        remote.append(url)
                        let (temp,r)=try await session.download(from:url)
                        defer {try? FileManager.default.removeItem(at:temp)}
                        guard (r as? HTTPURLResponse)?.statusCode==200,try SHA256.hash(data:Data(contentsOf:temp,options:.mappedIfSafe))==SHA256.hash(data:data) else {throw GPError.invalid("Không xác minh được tệp trên máy chủ.")}
                    }
                    var u=URLComponents()
                    u.scheme="itms-services";u.host=""
                    u.queryItems=[URLQueryItem(name:"action",value:"download-manifest"),URLQueryItem(name:"url",value:manifest.absoluteString)]
                    guard let link=u.url else {throw GPError.invalid("Không tạo được liên kết cài.")}
                    install=link;request(link)
                } else {
                    install=nil
                    for url in remote.reversed() {
                        var req=URLRequest(url:url)
                        req.httpMethod="DELETE";req.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
                        let (_,r)=try await session.data(for:req)
                        let code=(r as? HTTPURLResponse)?.statusCode ?? 0
                        guard [200,204,404].contains(code) else {throw GPError.invalid("Hãy xóa tệp trực tiếp trên máy chủ.")}
                        remote.removeAll{$0==url}
                    }
                    token="";info="Đã xóa bản trên máy chủ."
                }
            }catch {info=error.localizedDescription}
        }
    }
}
