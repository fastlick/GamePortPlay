import SwiftUI
import UniformTypeIdentifiers

let areas=["Downloads","Saves","Backups","Mods","Disabled"]
let names=["Tải về","Save","Bản sao lưu","Mod","Mod đã tách"]
struct FilesSection:View {
    let game:Game
    @EnvironmentObject var lib:Library
    @State var pick=false
    var body:some View {
        Section("Quản lý dữ liệu"){
            ForEach(areas.indices,id:\.self){ i in
                NavigationLink(names[i]){Folder(game:game,area:areas[i])}
            }
            Button("Chọn thư mục game trong Tệp"){pick=true}
            if lib.profiles[game.id]?.folder != nil {
                NavigationLink("Duyệt thư mục đã cấp quyền"){Folder(game:game,area:"External")}
                Button("Bỏ liên kết thư mục",role:.destructive){lib.profiles[game.id]?.folder=nil}
            }
            Text("Save và mod lưu riêng trong thư viện. Chép bản cần dùng vào đúng thư mục mà game hỗ trợ. Không tự thay đổi game.").font(.caption).foregroundStyle(.secondary)
        }.fileImporter(isPresented:$pick,allowedContentTypes:[.folder]){result in
            do {try lib.bind(result.get(),for:game)} catch {lib.message=error.localizedDescription}
        }
    }
}
struct Folder:View {
    let game:Game
    let area:String
    var sub:URL?=nil
    @EnvironmentObject var lib:Library
    @State var dir:URL?
    @State var root:URL?
    @State var files:[Entry]=[]
    @State var importNow=false
    @State var editing=false
    @State var rename:URL?
    @State var name=""
    @EnvironmentObject var host:SharedModel
    @State var importingIPA:URL?
    @State var deletion:URL?
    @State var busy=false
    @State var failure=""
    @State var edit:Entry?
    @State var scoped:URL?
    var body:some View {
        List{
            if !failure.isEmpty {Text(failure).foregroundStyle(.orange)}
            if busy {ProgressView("Đang xử lý…")}
            if dir != nil {
                Button("Nhập tệp hoặc thư mục",systemImage:"square.and.arrow.down"){importNow=true}
                Button("Thư mục mới",systemImage:"folder.badge.plus"){rename=nil;name="";editing=true}
                ForEach(files){ f in
                    VStack(alignment:.leading){
                        if f.directory {
                            NavigationLink(f.url.lastPathComponent){Folder(game:game,area:area,sub:f.url)}
                        } else {
                            Text(f.url.lastPathComponent).font(.headline)
                            Text(units(f.bytes)).font(.caption).foregroundStyle(.secondary)
                        }
                        HStack{
                            ShareLink(item:f.url){Label("Chia sẻ",systemImage:"square.and.arrow.up")}
                            Spacer()
                            Menu {
                                if area=="Downloads" && !f.directory && ["ipa","iso","img"].contains(f.url.pathExtension.lowercased()) {
                                    Button("Thiết lập cho game"){importingIPA=f.url}
                                }
                                Button("Đổi tên"){rename=f.url;name=f.url.lastPathComponent;editing=true}
                                if ["json","txt","ini","toml"].contains(f.url.pathExtension.lowercased()), f.bytes<524288,!f.directory {Button("Sửa bản văn"){edit=f}}
                                Button("Sao lưu bản mới"){copy(f.url,"Backups")}
                                if area != "Saves" {Button("Chép vào Save"){copy(f.url,"Saves")}}
                                if area != "Mods" {Button("Chép vào Mod"){copy(f.url,"Mods")}}
                                if area != "External" && lib.profiles[game.id]?.folder != nil {Button("Chép vào thư mục liên kết"){copy(f.url,"External")}}
                                if area=="Mods" || area=="Disabled" {
                                    Button(area=="Mods" ? "Tách khỏi kho Mod":"Đưa về kho Mod"){
                                        run {
                                            let dest=try Disk.dir(game.id,area=="Mods" ? "Disabled":"Mods")
                                            try Disk.fm.moveItem(at:f.url,to:Disk.unique(dest,f.url.lastPathComponent))
                                        }
                                    }
                                }
                                Button("Xóa",role:.destructive){deletion=f.url}
                            } label:{Label("Thao tác",systemImage:"ellipsis.circle")}
                        }.buttonStyle(.borderless).font(.subheadline)
                    }.padding(.vertical,5)
                }
                if files.isEmpty && !busy {Text("Thư mục trống").foregroundStyle(.secondary)}
            }
        }.disabled(busy)
        .navigationTitle(dir?.lastPathComponent ?? "Tệp")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear{
            do {
                if area=="External" {
                    let r=try lib.linked(game)
                    if scoped==nil && r.startAccessingSecurityScopedResource(){scoped=r}
                    root=r
                } else {root=try Disk.dir(game.id,area)}
                dir=sub ?? root;try reload()
            } catch {failure=error.localizedDescription}
        }
        .onDisappear{scoped?.stopAccessingSecurityScopedResource();scoped=nil}
        .fileImporter(isPresented:$importNow,allowedContentTypes:[.item,.folder],allowsMultipleSelection:true){result in
            guard let dir else {return}
            run {
                for file in try result.get() {
                    let grant=file.startAccessingSecurityScopedResource()
                    defer{if grant {file.stopAccessingSecurityScopedResource()}}
                    try Disk.duplicate(file,to:Disk.unique(dir,file.lastPathComponent))
                }
            }
        }
        .alert(rename==nil ? "Thư mục mới":"Đổi tên",isPresented:$editing){
            TextField("Tên",text:$name)
            Button("Hủy",role:.cancel){}
            Button("Lưu"){
                guard let dir else {return}
                let newName=name, old=rename
                run {
                    let dest=try Disk.unique(dir,newName)
                    if let old {try Disk.fm.moveItem(at:old,to:dest)} else {try Disk.fm.createDirectory(at:dest,withIntermediateDirectories:false)}
                }
            }
        }
        .confirmationDialog("Xóa vĩnh viễn \(deletion?.lastPathComponent ?? "") và toàn bộ nội dung?",isPresented:Binding(get:{deletion != nil},set:{if !$0 {deletion=nil}}),titleVisibility:.visible){
            if let target=deletion {Button("Xóa vĩnh viễn",role:.destructive){run {try Disk.fm.removeItem(at:target)}}}
        }
        .confirmationDialog("Chỉ nhập IPA hoặc Data tin cậy. Ứng dụng khách dùng chung vùng lưu trữ của trình chạy.",isPresented:Binding(get:{importingIPA != nil},set:{if !$0 {importingIPA=nil}}),titleVisibility:.visible) {
            if let url=importingIPA {
                Button("Tiếp tục"){lib.queueFiles([url],game:game,host:host)}
            }
        }
        .sheet(item:$edit){f in TextFile(file:f.url,game:game)}
    }
    func reload()throws{if let dir {files=try Disk.entries(dir);failure=""}}
    func run(_ action:@escaping ()throws->Void) {
        busy=true
        Task {
            do {try await Task.detached(priority:.userInitiated){try action()}.value;try reload()}
            catch {try? reload();failure=error.localizedDescription}
            busy=false
        }
    }
    func copy(_ file:URL,_ target:String){
        do {
            let dest=try target=="External" ? lib.linked(game):Disk.dir(game.id,target)
            run {
                let grant=dest.startAccessingSecurityScopedResource()
                defer{if grant {dest.stopAccessingSecurityScopedResource()}}
                var folder=dest
                if target=="Backups" {
                    folder=dest.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-"+UUID().uuidString.prefix(5))
                    try Disk.fm.createDirectory(at:folder,withIntermediateDirectories:false)
                }
                try Disk.duplicate(file,to:Disk.unique(folder,file.lastPathComponent))
            }
        } catch {failure=error.localizedDescription}
    }
}
struct TextFile:View {
    let file:URL, game:Game
    @State var content=""
    @State var initial:String?
    @State var errorText=""
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack{
            VStack{
                if !errorText.isEmpty {Text(errorText).foregroundStyle(.orange)}
                TextEditor(text:$content).autocorrectionDisabled().textInputAutocapitalization(.never).font(.system(.footnote,design:.monospaced))
            }.navigationTitle(file.lastPathComponent).navigationBarTitleDisplayMode(.inline)
            .toolbar{
                Button("Hủy"){dismiss()}
                Button("Lưu"){
                    do {
                        guard try String(contentsOf:file,encoding:.utf8)==initial else {throw GPError.invalid("Tệp đã thay đổi. Mở lại để tiếp tục.")}
                        if file.pathExtension.lowercased()=="json" {_=try JSONSerialization.jsonObject(with:Data(content.utf8),options:.fragmentsAllowed)}
                        let backups=try Disk.dir(game.id,"Backups").appendingPathComponent(UUID().uuidString)
                        try Disk.fm.createDirectory(at:backups,withIntermediateDirectories:false)
                        try Disk.duplicate(file,to:backups.appendingPathComponent(file.lastPathComponent))
                        try content.write(to:file,atomically:true,encoding:.utf8)
                        dismiss()
                    } catch {errorText=error.localizedDescription}
                }.disabled(initial==nil)
            }
            .onAppear{do{content=try String(contentsOf:file,encoding:.utf8);initial=content}catch{errorText=error.localizedDescription}}
        }
    }
}
struct Storage:View {
    @EnvironmentObject var lib:Library
    @State var amounts:[String:Int64]=[:]
    @State var available:Int64=0
    @State var total:Int64=0
    @State var used:Int64=0
    var body:some View {
        List{
            Section("Bộ nhớ máy"){
                if total>0 {ProgressView(value:Double(max(0,total-available)),total:Double(total))}
                Text("Còn trống \(units(available)) / \(units(total))")
                Text("Tệp trong GamePort Play • \(units(used))")
                Text("Không bao gồm dữ liệu ngoài thư viện và ứng dụng đã cài riêng.").font(.caption)
            }
            Section("Theo game"){
                ForEach(lib.all.sorted{amounts[$0.id,default:0]>amounts[$1.id,default:0]}) {g in
                    NavigationLink{List{FilesSection(game:g)}.navigationTitle(g.title)} label:{
                        HStack{Text(g.title);Spacer();Text(units(amounts[g.id,default:0])).foregroundStyle(.secondary)}
                    }
                }
            }
        }.navigationTitle("Quản lý tệp").task{await scan()}.refreshable{await scan()}
    }
    func scan()async {
        let v=try? Disk.home.resourceValues(forKeys:[.volumeTotalCapacityKey,.volumeAvailableCapacityKey])
        total=Int64(v?.volumeTotalCapacity ?? 0);available=Int64(v?.volumeAvailableCapacity ?? 0)
        amounts=await Task.detached {
            var result=[String:Int64]()
            for f in (try? Disk.entries(Disk.home)) ?? [] {result[f.url.lastPathComponent]=f.directory ? (try? Disk.size(f.url)) ?? 0:f.bytes}
            return result
        }.value
        used=amounts.values.reduce(0,+)
    }
}
