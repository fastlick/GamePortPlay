import SwiftUI
import WebKit
import UniformTypeIdentifiers

struct WebArcade:View {
    @State private var items=WebPack.library()
    @State private var picking=false
    @State private var playing:WebPack?
    @State private var removing:WebPack?
    @State private var importing=false
    @State private var note=""
    var body:some View {
        List {
            Section {
                Button("Nhập IPA HTML5 từ Tệp",systemImage:"tray.and.arrow.down"){picking=true}
                Button("Thử hai game mẫu",systemImage:"gamecontroller"){
                    let urls=["Orbit","Pulse"].compactMap{Bundle.main.url(forResource:$0,withExtension:"ipa",subdirectory:"WebDemos")}
                    if urls.count==2 {add(urls)} else {note="Không tìm thấy IPA mẫu."}
                }
                if importing {ProgressView("Đang kiểm tra IPA…")}
                if !note.isEmpty {Text(note).font(.footnote).textSelection(.enabled)}
            }.disabled(importing)
            Section("Game trong máy • "+String(items.count)){
                ForEach(items){game in
                    Button{playing=game} label:{
                        HStack {
                            Image(systemName:"play.circle.fill").font(.title)
                            VStack(alignment:.leading){Text(game.title).bold();Text(game.bundle).font(.caption).foregroundStyle(.secondary)}
                        }
                    }.swipeActions{Button("Xóa",role:.destructive){removing=game}}
                }
            }
            Section("Khả năng tương thích"){
                Text("Chỉ nhập IPA tin cậy có game web độc lập trong www hoặc public. Mỗi lần nhập tạo một bản riêng. Không nạp mã native, không dùng plugin iOS hoặc Data của LiveContainer. Game cần máy chủ hoặc cầu nối native có thể không chạy.")
                Text("Game lưu bằng localStorage hoặc IndexedDB có vùng lưu riêng. Xóa game sẽ xóa cả dữ liệu web của bản đó.")
            }.font(.footnote)
        }.navigationTitle("Chơi trực tiếp")
        .fileImporter(isPresented:$picking,allowedContentTypes:[.item],allowsMultipleSelection:true){result in
            if case .success(let urls)=result {add(urls)}
        }
        .fullScreenCover(item:$playing){game in WebPlayer(game:game)}
        .confirmationDialog("Xóa game và dữ liệu web?",isPresented:Binding(get:{removing != nil},set:{if !$0 {removing=nil}}),titleVisibility:.visible){
            if let game=removing {Button("Xóa",role:.destructive){
                do {
                    try FileManager.default.removeItem(at:game.folder)
                    items=WebPack.library()
                    WKWebsiteDataStore.remove(forIdentifier:game.id){error in
                        if let error {note=error.localizedDescription}
                    }
                } catch {note=error.localizedDescription}
            }}
        }
    }
    func add(_ urls:[URL]){
        importing=true;note=""
        Task {
            defer {importing=false}
            var messages=[String]()
            for url in urls {
                do {
                    let pack=try await Task.detached(priority:.userInitiated){try WebPack.unpack(url,into:WebPack.root)}.value
                    messages.append("Đã nhập • "+pack.title)
                } catch {messages.append(url.lastPathComponent+" • "+error.localizedDescription)}
            }
            items=WebPack.library();note=messages.joined(separator:"\n")
        }
    }
}

private struct WebPlayer:View {
    let game:WebPack
    @Environment(\.dismiss) var close
    @State private var reload=UUID()
    @State private var error=""
    var body:some View {
        VStack(spacing:0){
            HStack{
                Button("Đóng"){close()}
                Spacer()
                Text(game.title).lineLimit(1).bold()
                Spacer()
                Button("Tải lại"){error="";reload=UUID()}
            }.padding(12)
            if !error.isEmpty {Text(error).foregroundStyle(.orange).padding()}
            LocalGame(game:game,error:$error).id(reload)
        }.background(Color.black).preferredColorScheme(.dark)
    }
}

private struct LocalGame:UIViewRepresentable {
    let game:WebPack
    @Binding var error:String
    func makeCoordinator()->Delegate {Delegate($error)}
    func makeUIView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore=WKWebsiteDataStore(forIdentifier:game.id)
        config.allowsInlineMediaPlayback=true
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        let web=WKWebView(frame:.zero,configuration:config)
        web.isOpaque=false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate=context.coordinator
        let root=game.folder.appendingPathComponent("site",isDirectory:true)
        let rules=#"[{"trigger":{"url-filter":"^(https?|wss?|ftp)://.*"},"action":{"type":"block"}}]"#
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier:"GamePortOffline29",encodedContentRuleList:rules){[weak web] list,err in
            guard let web else {return}
            guard let list else {error=err?.localizedDescription ?? "Không khởi tạo được bộ lọc web.";return}
            web.configuration.userContentController.add(list)
            web.loadFileURL(root.appendingPathComponent("index.html"),allowingReadAccessTo:root)
        }
        return web
    }
    func updateUIView(_ uiView:WKWebView,context:Context){}
    final class Delegate:NSObject,WKNavigationDelegate {
        var message:Binding<String>
        init(_ m:Binding<String>){message=m}
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
            decisionHandler(action.request.url?.isFileURL==true ? .allow:.cancel)
        }
        func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){message.wrappedValue=error.localizedDescription}
        func webViewWebContentProcessDidTerminate(_ webView:WKWebView){message.wrappedValue="Game đã dừng. Hãy bấm Tải lại."}
    }
}
