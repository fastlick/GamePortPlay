import SwiftUI
import WebKit

struct Provider:Identifiable {
    var url:URL
    var expected:String?
    var id:String {url.absoluteString}
    static func matches(_ u:URL)->Bool {
        guard let host=u.host?.lowercased(),u.scheme=="https" else {return false}
        return ["gofile.io","buzzheavier.com","dropdrive.rip"].contains{host==$0 || host.hasSuffix("."+$0)}
    }
}

@MainActor final class ProviderSession:NSObject,ObservableObject,WKNavigationDelegate,WKDownloadDelegate,WKUIDelegate {
    @Published var status="Chọn tệp trên trang nguồn. Giữ cửa sổ mở khi tải."
    @Published var ready:URL?
    @Published var site=""
    @Published var busy=false
    private var pending:URL?
    private var transfer:WKDownload?
    private var observation:NSKeyValueObservation?
    let web:WKWebView
    override init(){
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        web=WKWebView(frame:.zero,configuration:config)
        super.init()
        web.navigationDelegate=self
        web.uiDelegate=self
    }
    func stop(){
        web.stopLoading()
        transfer?.cancel { _ in }
        observation=nil
        transfer=nil
        if let pending {try? FileManager.default.removeItem(at:pending.deletingLastPathComponent())}
        pending=nil
    }
    func webView(_ webView:WKWebView,createWebViewWith configuration:WKWebViewConfiguration,for action:WKNavigationAction,windowFeatures:WKWindowFeatures)->WKWebView? {
        if action.targetFrame==nil,let url=action.request.url,Provider.matches(url) {webView.load(action.request)}
        return nil
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
        guard let u=action.request.url,["https","blob","about"].contains(u.scheme ?? "") else {decisionHandler(.cancel);return}
        if action.shouldPerformDownload || Unpack.accepted.contains(u.pathExtension.lowercased()) {
            decisionHandler(.download)
        } else {decisionHandler(.allow)}
    }
    func webView(_ webView:WKWebView,decidePolicyFor response:WKNavigationResponse,decisionHandler:@escaping (WKNavigationResponsePolicy)->Void){
        let r=response.response
        if response.isForMainFrame,let u=r.url {
            if !response.canShowMIMEType || Unpack.accepted.contains(((r.suggestedFilename ?? "") as NSString).pathExtension.lowercased()) {
                decisionHandler(.download);return
            }
            guard Provider.matches(u) else {status="Đã chặn chuyển trang ngoài dịch vụ.";decisionHandler(.cancel);return}
            site=u.host ?? ""
        }
        decisionHandler(.allow)
    }
    func webView(_ webView:WKWebView,navigationAction:WKNavigationAction,didBecome download:WKDownload){download.delegate=self}
    func webView(_ webView:WKWebView,navigationResponse:WKNavigationResponse,didBecome download:WKDownload){download.delegate=self}
    func download(_ download:WKDownload,decideDestinationUsing response:URLResponse,suggestedFilename name:String,completionHandler:@escaping (URL?)->Void){
        guard transfer==nil,ready==nil else {completionHandler(nil);return}
        do {
            try Disk.valid(name)
            guard ["https","blob"].contains(response.url?.scheme ?? ""),!(response.mimeType ?? "").contains("html"),
                  (200...299).contains((response as? HTTPURLResponse)?.statusCode ?? 200),
                  Unpack.accepted.contains((name as NSString).pathExtension.lowercased()) else {throw GPError.invalid("Tệp không hỗ trợ. Chọn đúng IPA hoặc Data.")}
            let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:tmp,withIntermediateDirectories:false)
            pending=tmp.appendingPathComponent(name)
            busy=true
            transfer=download
            status="Đang tải "+name
            observation=download.progress.observe(\.completedUnitCount,options:.new){[weak self] p,_ in
                let bytes=p.completedUnitCount
                Task { @MainActor in if self?.busy==true {self?.status=name+" • "+units(bytes)} }
            }
            completionHandler(pending)
        } catch {status=error.localizedDescription;completionHandler(nil)}
    }
    func downloadDidFinish(_ download:WKDownload){
        guard download===transfer else {return}
        observation=nil;transfer=nil;busy=false
        ready=pending
        status="Chỉ nhập tệp từ nguồn tin cậy. IPA có quyền truy cập dữ liệu trong trình chạy."
    }
    func download(_ download:WKDownload,didFailWithError error:Error,resumeData:Data?){
        guard download===transfer else {return}
        busy=false;transfer=nil;observation=nil
        status=error.localizedDescription
        stop()
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error) {
        if (error as NSError).code != NSURLErrorCancelled && !busy {status=error.localizedDescription}
    }
}

struct ProviderPage:UIViewRepresentable {
    let session:ProviderSession
    let url:URL
    func makeUIView(context:Context)->WKWebView {session.web.load(URLRequest(url:url));return session.web}
    func updateUIView(_ view:WKWebView,context:Context){}
}
struct ProviderSheet:View {
    let game:Game
    let item:Provider
    @StateObject private var session=ProviderSession()
    @EnvironmentObject var lib:Library
    @EnvironmentObject var host:SharedModel
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack {
            VStack {
                Text(session.status).font(.footnote).padding(.horizontal)
                if let u=session.ready {
                    Text(u.lastPathComponent).bold()
                    Button("Nhập vào "+game.title){
                        do {
                            if item.expected=="Data" && u.pathExtension.lowercased()=="ipa" {throw GPError.invalid("Nguồn Data trả IPA. Hãy kiểm tra lại.")}
                            let dest=try Disk.unique(Disk.dir(game.id,"Downloads"),u.lastPathComponent)
                            try Disk.fm.moveItem(at:u,to:dest)
                            lib.queueFiles([dest],game:game,host:host,expected:item.expected)
                            dismiss()
                        } catch {session.status=error.localizedDescription}
                    }.buttonStyle(.borderedProminent)
                } else {
                    if session.busy {ProgressView()}
                    ProviderPage(session:session,url:item.url).disabled(session.busy)
                }
            }
            .navigationTitle(session.site.isEmpty ? (item.url.host ?? ""):session.site)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Quay lại"){session.web.goBack()}.disabled(session.busy || session.ready != nil)
                Button(session.busy ? "Hủy tải":"Đóng"){dismiss()}
            }
        }.interactiveDismissDisabled(session.busy).onDisappear{session.stop()}
    }
}
