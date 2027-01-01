import SwiftUI
import UIKit
import UniformTypeIdentifiers
import SafariServices

let mint=Color(red:0.36,green:0.94,blue:0.78)
let surface=Color(red:0.045,green:0.065,blue:0.11)
let tile=Color(red:0.095,green:0.13,blue:0.195)
struct GamePortHub:View {
    @StateObject private var lib=Library.shared
    @StateObject private var transfers=Transfers.shared
    @EnvironmentObject var host:SharedModel
    @State private var refreshed=false
    @Environment(\.scenePhase) private var phase
    var body:some View {
        NavigationStack {
            Home(owned:lib.selected==1)
        }
        .environmentObject(lib).environmentObject(transfers)
        .preferredColorScheme(.dark).tint(mint)
        .onChange(of:transfers.rows.map{$0.saved},initial:true){_,_ in lib.continueSetup(host)}
        .onChange(of:phase){_,_ in lib.continueSetup(host)}
        .onChange(of:host.selectedTab){_,_ in lib.continueSetup(host)}
        .alert("GamePort Play",isPresented:Binding(get:{lib.message != nil},set:{if !$0 {lib.message=nil}})){Button("Đóng"){lib.message=nil}} message:{Text(lib.message ?? "")}
        .task {
            if !refreshed && UserDefaults.standard.object(forKey:"gp.sync") as? Bool != false {refreshed=true;await lib.sync()}
        }
    }
}
struct Cover:View {
    var game:Game
    var body:some View {
        ZStack {
            LinearGradient(colors:[.indigo,tile],startPoint:.topLeading,endPoint:.bottomTrailing)
            Image(systemName:"gamecontroller.fill").font(.title).foregroundStyle(.white.opacity(0.5))
            if let s=game.img {
                if s.hasPrefix("data:image/"),let tail=s.split(separator:",").last,let bytes=Data(base64Encoded:String(tail)),let pic=UIImage(data:bytes) {
                    Image(uiImage:pic).resizable().scaledToFill()
                } else if let url=Catalog.web(s) {
                    AsyncImage(url:url){phase in if let img=phase.image {img.resizable().scaledToFill()} }
                }
            }
        }
    }
}
struct Home:View {
    @EnvironmentObject var lib:Library
    var owned=false
    @EnvironmentObject var host:SharedModel
    @State var query=""
    @State var filter=0
    @State var adding=false
    @State var customName=""
    var list:[Game] {
        var a=(owned ? lib.all:lib.games).filter {g in
            let p=lib.profiles[g.id] ?? Profile()
            let included = !owned || g.id.hasPrefix("local-") || p.favorite || !p.route.isEmpty || p.folder != nil || p.last != nil || Disk.fm.fileExists(atPath:Disk.home.appendingPathComponent(g.id).path)
            return included && (filter != 1 || p.favorite) && (filter != 2 || p.last != nil) && (query.isEmpty || (g.title+" "+(g.genre ?? "")).localizedCaseInsensitiveContains(query))
        }
        if filter==2 {a.sort{ (lib.profiles[$0.id]?.last ?? .distantPast) > (lib.profiles[$1.id]?.last ?? .distantPast)}}
        return a
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Image(systemName:"gamecontroller.fill").foregroundStyle(mint).font(.title2)
                    Text(owned ? "Thư viện" : "GamePort").bold().font(.title2)
                    if !owned {Text("PLAY").font(.caption.bold()).tracking(1.6).foregroundStyle(mint)}
                    Spacer()
                    if owned {
                        Button {customName="";adding=true} label:{Image(systemName:"plus.circle.fill").font(.title2)}.accessibilityLabel("Thêm game cá nhân")
                    }
                    if lib.syncing {ProgressView()} else {Button {Task{await lib.sync()}} label:{Image(systemName:"arrow.clockwise").padding(8)}.accessibilityLabel("Đồng bộ")}
                }
                Picker("Kho game",selection:$lib.selected){Text("Khám phá").tag(0);Text("Thư viện").tag(1)}.pickerStyle(.segmented)
                NavigationLink {GPModules()} label:{HStack {Image(systemName:"cpu.fill").font(.title);VStack(alignment:.leading){Text("Game native").font(.headline);Text("2 game tích hợp • Kiểm tra IPA").font(.caption)};Spacer();Image(systemName:"chevron.right")}.padding(14).foregroundStyle(.black).background(mint,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(.plain)
                NavigationLink {WebArcade()} label:{HStack {Image(systemName:"gamecontroller.fill").font(.title);VStack(alignment:.leading){Text("Game HTML5").font(.headline);Text("IPA HTML5 • Không cần bật JIT").font(.caption)};Spacer();Image(systemName:"chevron.right")}.padding(14).foregroundStyle(mint).background(mint.opacity(0.12),in:RoundedRectangle(cornerRadius:16))}.buttonStyle(.plain)
                HStack {
                    Button {host.selectedTab="apps"} label:{Label("IPA · \(host.apps.filter{!$0.appInfo.isLocked}.count)",systemImage:"square.stack.3d.up.fill")}
                    Spacer()
                    NavigationLink {Jobs()} label:{Image(systemName:"arrow.down.circle").padding(7)}.accessibilityLabel("Tải về")
                    NavigationLink {Storage()} label:{Image(systemName:"folder").padding(7)}.accessibilityLabel("Tệp")
                    NavigationLink {GPSettings()} label:{Image(systemName:"slider.horizontal.3").padding(7)}.accessibilityLabel("Cấu hình")
                }.font(.headline)
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("Tìm game, thể loại",text:$query)
                    if !query.isEmpty {Button {query=""} label:{Image(systemName:"xmark.circle.fill")}}
                }.padding(12).background(tile,in:RoundedRectangle(cornerRadius:14))
                if owned {Picker("Lọc",selection:$filter){Text("Tất cả").tag(0);Text("Yêu thích").tag(1);Text("Gần đây").tag(2)}.pickerStyle(.segmented)}
                if !owned, query.isEmpty, let g=list.first {
                    NavigationLink {Detail(game:g)} label:{
                        Color.clear.frame(height:246).overlay {Cover(game:g)}
                            .overlay(LinearGradient(colors:[.clear,.black.opacity(0.92)],startPoint:.top,endPoint:.bottom))
                            .overlay(alignment:.bottomLeading){
                                VStack(alignment:.leading,spacing:8){
                                    Text("MỚI CẬP NHẬT").tracking(1.8).font(.caption2.bold()).foregroundStyle(mint)
                                    Text(g.title).multilineTextAlignment(.leading).font(.title2.bold()).lineLimit(3)
                                    Label("Xem game",systemImage:"arrow.up.right").font(.subheadline.bold()).padding(.horizontal,14).padding(.vertical,9).background(mint,in:Capsule()).foregroundStyle(.black)
                                }.padding(18)
                            }.clipShape(RoundedRectangle(cornerRadius:22))
                    }.buttonStyle(.plain)
                }
                HStack {Text(owned ? "Đã lưu" : "Danh mục").font(.title3.bold());Spacer();Text("\(list.count) game").font(.subheadline).foregroundStyle(.secondary)}
                if list.isEmpty {ContentUnavailableView("Chưa có game",systemImage:"gamecontroller",description:Text("Thử tìm tên khác hoặc nhấn trái tim trong trang game."))}
                LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:14)],spacing:20){
                    ForEach(list){g in
                        NavigationLink {Detail(game:g)} label:{
                            VStack(alignment:.leading,spacing:6){
                                Color.clear.aspectRatio(0.82,contentMode:.fit).overlay{Cover(game:g)}.clipShape(RoundedRectangle(cornerRadius:15))
                                Text(g.title).font(.subheadline.bold()).lineLimit(2,reservesSpace:true).multilineTextAlignment(.leading)
                                Text(g.size ?? g.genre ?? "Game").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(16)
        }.alert("Thêm game cá nhân",isPresented:$adding){
            TextField("Tên game",text:$customName)
            Button("Hủy",role:.cancel){}
            Button("Thêm"){lib.add(customName);query="";filter=0}
        } message:{Text("Tạo mục mới rồi chọn IPA đã nhập hoặc Phím tắt.")}
        .background(surface).refreshable{await lib.sync()}.toolbar(.hidden,for:.navigationBar)
    }
}
struct Browser:UIViewControllerRepresentable {
    var url:URL
    func makeUIViewController(context:Context)->SFSafariViewController {SFSafariViewController(url:url)}
    func updateUIViewController(_ uiViewController:SFSafariViewController,context:Context){}
}
struct Detail:View {
    let game:Game
    @EnvironmentObject var lib:Library
    @EnvironmentObject var transfers:Transfers
    @Environment(\.openURL) var open
    @State var browser:URL?
    @State var remove=false
    @Environment(\.dismiss) var dismiss
    @State var direct=""
    @State var confirm:URL?
    @State var config=false
    @EnvironmentObject var host:SharedModel
    var profile:Binding<Profile> {Binding(get:{lib.profiles[game.id] ?? Profile()},set:{lib.profiles[game.id]=$0})}
    var p:Profile {profile.wrappedValue}
    func play(){
        if let scheme=p.launchScheme,let u=GPLink.url(scheme){
            open(u){ok in
                if ok {lib.profiles[game.id,default:Profile()].last=Date()}
                else {lib.message="Không mở được game. Kiểm tra bản cài hoặc dùng Phím tắt."}
            }
            return
        }
        if !p.shortcut {
            guard GPDevelopmentHost() else {config=true;return}
            guard let guest=host.apps.first(where:{$0.appInfo.relativeBundlePath==p.route && !$0.appInfo.isLocked && !$0.appInfo.isHidden}),
                  let id=guest.appInfo.bundleIdentifier(),id==p.guestID else {config=true;return}
            guard !guest.uiIsJITNeeded else {lib.message="IPA này hiện yêu cầu JIT. Hãy chọn game hỗ trợ JIT-less.";return}
            lib.profiles[game.id,default:Profile()].last=Date()
            if let folder=p.dataContainer,guest.uiSelectedContainer?.folderName != folder {lib.message="Chọn lại vùng Data trong kho IPA.";return}
            host.appRequest = .gpPlay(p.route,id)
            host.selectedTab="apps"
            return
        }
        guard let url=Launch.shortcut(p.route) else {config=true;return}
        open(url){ accepted in
            if accepted {lib.profiles[game.id,default:Profile()].last=Date()}
            else {lib.message="Không chuyển được yêu cầu. Kiểm tra Phím tắt."}
        }
    }
    var body:some View {
        List{
            Section {
                Color.clear.frame(height:190).overlay{Cover(game:game)}.clipped().listRowInsets(EdgeInsets())
                Text(game.title).font(.title2.bold())
                Text([game.genre,game.size].compactMap{$0}.joined(separator:"  •  ")).foregroundStyle(.secondary).font(.footnote)
                Button(action:play){Label(p.launchScheme != nil ? "Mở game đã cài" : (p.route.isEmpty || (!GPDevelopmentHost() && !p.shortcut) ? "Thiết lập chơi" : "Chơi"),systemImage:"play.fill").bold().frame(maxWidth:.infinity).padding(12).background(mint,in:RoundedRectangle(cornerRadius:12)).foregroundStyle(.black)}.buttonStyle(.plain)
                Button("Cấu hình khởi chạy"){config=true}
                if let s=game.summary {Text(s).font(.subheadline)}
                if game.id.hasPrefix("local-") {Button("Gỡ mục khỏi thư viện",role:.destructive){remove=true}}
            }
            if !GPDevelopmentHost(){
                Section("Game cài riêng"){
                    Text("Bản cài thiếu get-task-allow. Với IPA HTML5, dùng Chơi trực tiếp ở trang Play. Cài game native hỗ trợ chạy không JIT riêng trên iPhone, rồi chọn Cấu hình khởi chạy. IPA tải về chỉ được lưu. Data cần nhập riêng.")
                }
            }
            QuickSetup(game:game)
            Section(game.id.hasPrefix("local-") ? "Nguồn tải riêng":"Bản tải trên GamePort"){
                ForEach(Array((game.actions ?? []).enumerated()),id:\.offset){ _,r in
                    if let u=r.url {
                        HStack{
                            Button{browser=u} label:{Label(r.label,systemImage:"safari").multilineTextAlignment(.leading)}
                            Spacer()
                            Menu {Button("Tải liên kết trực tiếp"){confirm=u};ShareLink(item:u)} label:{Image(systemName:"ellipsis.circle").padding(6)}
                        }.buttonStyle(.borderless)
                    }
                }
            }
            FilesSection(game:game)
            Section("Hiệu năng"){
                NavigationLink("Ghi chú cấu hình"){Notes(game:game,notes:profile.notes)}
            }
        }
        .toolbar {Button {profile.favorite.wrappedValue.toggle()} label:{Image(systemName:p.favorite ? "heart.fill":"heart")}.accessibilityLabel("Yêu thích")}
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented:Binding(get:{browser != nil},set:{if !$0 {browser=nil}})){if let u=browser {Browser(url:u).ignoresSafeArea()}}
        .confirmationDialog("Gỡ mục và cấu hình? Tệp đã lưu vẫn còn trong ứng dụng Tệp.",isPresented:$remove,titleVisibility:.visible){
            Button("Gỡ",role:.destructive){dismiss();lib.custom.removeAll{$0.id==game.id};lib.profiles[game.id]=nil}
        }
        .sheet(isPresented:$config,onDismiss:{lib.continueSetup(host)}){Route(profile:profile)}
        .confirmationDialog("Tải từ \(confirm?.host ?? "")?",isPresented:Binding(get:{confirm != nil},set:{if !$0 {confirm=nil}}),titleVisibility:.visible){
            if let u=confirm {Button("Tải vào \(game.title)"){transfers.start(u,game);lib.profiles[game.id,default:Profile()].favorite=true;lib.message="Đã thêm vào hàng tải."}}
        } message:{Text("Còn trống \(units(Disk.available())). Tệp IPA sẽ không tự cài.")}
    }
}
struct Route:View {
    @Binding var profile:Profile
    @Environment(\.dismiss) var dismiss
    @State var draft=""
    @State var mode=0
    @State var picking=false
    @State var reading=false
    @State var note=""
    @State var schemes=[String]()
    @EnvironmentObject var host:SharedModel
    var body:some View {
        NavigationStack{
            Form{
                Picker("Mở bằng",selection:$mode){
                    Text("Game đã cài").tag(0)
                    Text("Phím tắt").tag(1)
                    if GPDevelopmentHost(){Text("IPA").tag(2)}
                }.pickerStyle(.segmented).onChange(of:mode){_,v in
                    draft=v==0 ? (profile.launchScheme ?? "") : (profile.shortcut ? profile.route:"")
                }
                if mode==0 {
                    Section("Liên kết mở game"){
                        Button("Tìm liên kết trong IPA"){picking=true}.disabled(reading)
                        if reading {ProgressView()}
                        if !note.isEmpty {Text(note)}
                        ForEach(schemes,id:\.self){scheme in
                            Button(scheme+"://"){draft=scheme}
                        }
                        TextField("Tên scheme, ví dụ mygame",text:$draft).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Text("Game phải được cài riêng. Một IPA có thể khai báo nhiều liên kết, kể cả đăng nhập. Chỉ chọn liên kết mở game bạn tin cậy. Nếu không có, dùng Phím tắt.").font(.footnote)
                        Button("Lưu liên kết"){
                            guard let scheme=GPLink.url(draft)?.scheme else {return}
                            profile.launchScheme=scheme;profile.route="";profile.shortcut=false;profile.guestID=nil;profile.favorite=true;dismiss()
                        }.disabled(GPLink.url(draft)==nil)
                    }
                } else if mode==1 {
                    Text("Trong ứng dụng Phím tắt, tạo phím tắt với tác vụ Mở ứng dụng, chọn game đã cài rồi nhập tên phím tắt bên dưới.")
                    TextField("Tên phím tắt",text:$draft)
                    Button("Lưu"){profile.launchScheme=nil;profile.shortcut=true;profile.guestID=nil;profile.route=draft;profile.favorite=true;dismiss()}.disabled(Launch.shortcut(draft)==nil)
                } else if GPDevelopmentHost(){
                    Section("IPA trong GamePort Play") {
                        Button("Mở kho IPA để nhập game"){dismiss();host.selectedTab="apps"}
                        ForEach(host.apps.filter{!$0.appInfo.isLocked && !$0.appInfo.isHidden},id:\.self){ app in
                            if let path=app.appInfo.relativeBundlePath,let id=app.appInfo.bundleIdentifier() {
                                Button {
                                    if profile.route != path {profile.dataContainer=nil;profile.dataLocation=nil};profile.launchScheme=nil;profile.shortcut=false;profile.guestID=id;profile.route=path;dismiss()
                                } label:{
                                    VStack(alignment:.leading){
                                        Text(app.appInfo.displayName() ?? path).bold()
                                        Text(app.uiIsJITNeeded ? "Yêu cầu JIT" : id).font(.caption)
                                    }
                                }.disabled(app.uiIsJITNeeded)
                            }
                        }
                    }
                    Text("Dùng dấu + trong kho IPA để nhập game. Thiết lập ký JIT-less trong Settings của LiveContainer tích hợp. Game bị khóa, bị ẩn hoặc cần JIT không thể gán tại đây.").font(.footnote)
                }
                Button("Bỏ liên kết",role:.destructive){profile.route="";profile.guestID=nil;profile.launchScheme=nil;profile.shortcut=false;dismiss()}
            }.navigationTitle("Cách mở game").toolbar{Button("Đóng"){dismiss()}}
        }.onAppear{
            schemes=profile.detectedSchemes ?? []
            mode=profile.shortcut ? 1 : (profile.launchScheme != nil || !GPDevelopmentHost() ? 0:2)
            draft=profile.launchScheme ?? (profile.shortcut ? profile.route:"")
        }.fileImporter(isPresented:$picking,allowedContentTypes:[.item]){result in
            guard case .success(let u)=result else {return}
            reading=true;note="";schemes=[];draft=""
            Task {
                defer {reading=false}
                do {
                    schemes=try await Task.detached{try GPStandalone.scan(u)}.value
                    note=schemes.isEmpty ? "Không tìm thấy liên kết phù hợp. Chọn Phím tắt.":"Chạm một liên kết rồi lưu."
                } catch {note=error.localizedDescription}
            }
        }
    }
}
struct Notes:View{
    let game:Game
    @Binding var notes:String
    var body:some View{
        Form{
            Section("Gợi ý cho iPhone 12 Pro"){
                if ["fifa-21","naruto-x-boruto-storm-connections"].contains(game.id) {
                    Text("Bản DmIOS đã khảo sát có tùy chọn tạo khung hình. Thử tắt trong game trước khi đo độ trễ và độ ổn định.")
                } else {Text("Nếu game có tùy chọn FPS, hãy thử giới hạn 30 FPS, sau đó tăng dần khi máy chạy ổn định.")}
                Text("Ghi chú chỉ lưu trong GamePort Play. Hãy áp dụng các tùy chọn được hỗ trợ trong game.").font(.caption)
            }
            Section("Thiết lập của tôi"){TextEditor(text:$notes).frame(minHeight:170)}
        }.navigationTitle("Cấu hình")
    }
}
struct Jobs:View {
    @EnvironmentObject var transfers:Transfers
    var body:some View {
        List{
            ForEach(transfers.rows){r in
                VStack(alignment:.leading,spacing:8){
                    Text(r.name).font(.headline)
                    if r.active {ProgressView(value:r.progress)}
                    Text(r.status).font(.caption)
                    if r.active {HStack{Button(r.status=="Tạm dừng" ? "Tiếp tục":"Tạm dừng"){transfers.control(r,stop:false)};Spacer();Button("Hủy",role:.destructive){transfers.control(r,stop:true)}}.buttonStyle(.borderless)}
                }
            }
            if !transfers.rows.isEmpty {Button("Xóa lịch sử đã kết thúc"){transfers.rows.removeAll{!$0.active}}}
        }.overlay{if transfers.rows.isEmpty {ContentUnavailableView("Chưa có lượt tải",systemImage:"arrow.down.circle",description:Text("Mở chi tiết game để tải tệp trực tiếp."))}}.navigationTitle("Tải về")
    }
}
struct GPSettings:View{
    @EnvironmentObject var lib:Library
    @AppStorage("gp.sync") var sync=true
    var body:some View{
        Form{
            Section("GamePort Play 3.0.0 • ARM64"){
                NavigationLink("Chuyển game và Data"){GPMoveView()}
                Toggle("Đồng bộ khi mở",isOn:$sync)
                Button("Đồng bộ ngay"){Task{await lib.sync()}}.disabled(lib.syncing)
                Text(lib.source).font(.footnote)
                Link("Website GamePort",destination:Catalog.home)
            }
            Section("Chạy game"){
                Text("LiveContainer 3.8.18 tích hợp • JIT-less. Chỉ nhập IPA tin cậy vì các game chạy trong cùng ứng dụng. Gần đây ghi nhận yêu cầu mở, chưa xác nhận game chạy thành công.")
                Text("Bản tùy biến của GamePort, không phải bản phát hành chính thức của LiveContainer. Giấy phép AGPL-3.0. Không có bảo hành.")
                Link("Mã nguồn và hướng dẫn",destination:URL(string:"https://github.com/fastlick/GamePortPlay/tree/main/GamePortPlay")!)
                Link("LiveContainer và giấy phép",destination:URL(string:"https://github.com/LiveContainer/LiveContainer/blob/527ea7ec64b4a2ac9de4016cc7d20969a32e81f1/LICENSE")!)
                Link("Tài liệu LiveContainer",destination:URL(string:"https://livecontainer.github.io/")!)
            }
        }.navigationTitle("Cài đặt")
    }
}
struct QuickSetup:View {
    let game:Game
    @EnvironmentObject var host:SharedModel
    @EnvironmentObject var lib:Library
    @EnvironmentObject var transfers:Transfers
    @State var ipa=""
    @State var dataURL=""
    @State var confirm=false
    @State var selecting=false
    @State var provider:Provider?
    @State var directory=""
    var profile:Profile {lib.profiles[game.id] ?? Profile()}
    var sources:[(String,URL)] {
        var items=[(String,URL)]()
        for (role,override) in [("IPA",ipa),("Data",dataURL)] {
            if !override.isEmpty {
                guard override.hasPrefix("https://"),let u=Catalog.web(override) else {return []}
                items.append((role,u))
            } else if (role != "IPA" || profile.route.isEmpty),let u=game.actions?.first(where:{PackagePlan.role($0.label)==role})?.url {
                items.append((role,PackagePlan.download(u)))
            }
        }
        return items.filter{!Provider.matches($0.1)}
    }
    var body:some View {
        Section("Cài nhanh") {
            if host.multiLCStatus != 2 {NavigationLink {GPCertView()} label:{Label("Certificate Manager",systemImage:"person.badge.key")}}
            if let note=profile.setup {Text(note).font(.footnote)}
            if let path=profile.dataLocation {Label(path,systemImage:"folder.fill").font(.caption).textSelection(.enabled)}
            ForEach(Array((game.actions ?? []).enumerated()),id:\.offset){_,r in
                if let u=r.url,Provider.matches(u) {
                    Button {provider=Provider(url:u,expected:PackagePlan.role(r.label))} label:{
                        Label(r.label+" • "+(u.host ?? ""),systemImage:"arrow.down.app")
                    }
                }
            }
            DisclosureGroup("Thư mục Data • "+(profile.dataDir.map{"Documents/"+$0} ?? "Tự nhận diện")) {
                Text("Nếu chưa có quy tắc, nhập thư mục con theo hướng dẫn game hoặc để trống cho Documents. Giữ nguyên tên tệp.").font(.caption)
                TextField("Ví dụ Data/Game",text:$directory).autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Lưu và gắn Data đang chờ"){
                    let parts=directory.split(separator:"/").map(String.init)
                    do {
                        guard parts.count<=12 else {throw GPError.invalid("Đường dẫn quá dài.")}
                        for part in parts {try Disk.valid(part)}
                        lib.profiles[game.id,default:Profile()].dataDir=parts.joined(separator:"/")
                        lib.continueSetup(host)
                    } catch {lib.message=error.localizedDescription}
                }
                Button("Chỉ dùng quy tắc tự động"){lib.profiles[game.id]?.dataDir=nil;directory=""}
            }.onAppear{directory=profile.dataDir ?? ""}
            TextField("URL IPA thay thế (tùy chọn)",text:$ipa).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("URL Data thay thế (tùy chọn)",text:$dataURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Tải link trực tiếp và thiết lập",systemImage:"arrow.down.circle.fill"){confirm=true}
                .disabled(sources.isEmpty || transfers.rows.contains{$0.game==game.id && $0.active} || lib.importing != nil)
            Button("Chọn IPA và Data từ Tệp",systemImage:"folder.badge.plus"){selecting=true}
            if GPDevelopmentHost(){Text("Chỉ chọn IPA tin cậy. GamePort sẽ tự nhập và ghép game. Nếu cần xác minh, mở trang bên dưới rồi chọn tệp đã tải. ZIP và RAR tự giải nén. Chọn từng nguồn chia sẻ ở trên, giữ cửa sổ mở đến khi tải xong.").font(.caption).foregroundStyle(.secondary)}
            ForEach(Array(transfers.rows.filter{$0.game==game.id}.prefix(3))){job in
                VStack(alignment:.leading){
                    Text(job.name).font(.caption.bold()).lineLimit(1)
                    if job.active {ProgressView(value:job.progress)}
                    Text(job.status).font(.caption)
                }
            }
        }
        .sheet(item:$provider){ProviderSheet(game:game,item:$0)}
        .fileImporter(isPresented:$selecting,allowedContentTypes:[.item],allowsMultipleSelection:true){result in
            if case .success(let files)=result {
                let n=files.filter{$0.pathExtension.lowercased()=="ipa"}.count
                guard n<=1,files.count<=2 else {lib.message="Chọn tối đa một IPA và một tệp Data cho mỗi game.";return}
                lib.queueFiles(files,game:game,host:host)
            }
        }
        .alert("Tải và tự nhập game?",isPresented:$confirm){
            Button("Hủy",role:.cancel){}
            Button("Tải và thiết lập"){
                lib.profiles[game.id,default:Profile()].favorite=true
                for (role,u) in sources {transfers.start(u,game,role:role)}
            }
        } message:{
            Text(sources.map{$0.0+" • "+($0.1.host ?? "")}.joined(separator:"\n")+"\nChỉ xác nhận nguồn tin cậy. IPA dùng chung vùng bảo mật. Không ghi đè Data.")
        }
    }
}
