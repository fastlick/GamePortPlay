import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct Profile: Codable {
    var favorite=false, shortcut=false
    var route="", notes=""
    var last: Date?
    var folder:Data?
    var guestID:String?, dataDir:String?, launchScheme:String?, detectedSchemes:[String]?
    var dataLocation:String?, setup:String?, dataContainer:String?
}
struct Entry:Identifiable {
    var id:URL {url}
    let url:URL
    let bytes:Int64
    let directory:Bool
}
enum Disk {
    static let fm=FileManager.default
    static let home=fm.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("GamePort",isDirectory:true)
    static let app=fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("GamePort",isDirectory:true)
    static func valid(_ name:String) throws {
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains("\\"), name.utf8.count<220 else {throw GPError.invalid("Tên tệp không hợp lệ.")}
    }
    static func dir(_ id:String,_ section:String) throws ->URL {
        guard Catalog.validID(id),["Downloads","Saves","Mods","Backups","Disabled"].contains(section) else {throw GPError.invalid("Đường dẫn sai.")}
        let u=home.appendingPathComponent(id).appendingPathComponent(section)
        try fm.createDirectory(at:u,withIntermediateDirectories:true)
        return u
    }
    static func available()->Int64 {
        (try? home.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
    }
    static func entries(_ u:URL)throws->[Entry] {
        let keys:Set<URLResourceKey>=[.fileSizeKey,.isDirectoryKey,.isSymbolicLinkKey]
        return try fm.contentsOfDirectory(at:u,includingPropertiesForKeys:Array(keys), options:.skipsHiddenFiles).compactMap { f -> Entry? in
            let v=try f.resourceValues(forKeys:keys)
            if v.isSymbolicLink==true {return nil}
            return Entry(url:f,bytes:Int64(v.fileSize ?? 0),directory:v.isDirectory==true)
        }.sorted{$0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending}
    }
    static func size(_ u:URL)throws->Int64 {
        try entries(u).reduce(Int64(0)) { total,e in
            if e.directory {return total + (try size(e.url))}
            return total+e.bytes
        }
    }
    static func unique(_ dir:URL,_ name:String)throws->URL {
        try valid(name)
        let url=dir.appendingPathComponent(name)
        guard !fm.fileExists(atPath:url.path) else {throw GPError.invalid("Tên đã tồn tại. Hãy đổi tên trước để tránh ghi đè.")}
        return url
    }
    static func duplicate(_ file:URL,to dest:URL)throws {
        guard !dest.standardizedFileURL.path.hasPrefix(file.standardizedFileURL.path+"/") else {throw GPError.invalid("Không sao chép vào thư mục con.")}
        let staging=dest.deletingLastPathComponent().appendingPathComponent(".gp-"+UUID().uuidString)
        defer {try? fm.removeItem(at:staging)}
        try fm.copyItem(at:file,to:staging)
        try fm.moveItem(at:staging,to:dest)
    }
}
func units(_ n:Int64)->String {ByteCountFormatter.string(fromByteCount:n,countStyle:.file)}

struct Download:Codable,Identifiable {
    var id:Int, game:String, name:String
    var progress:Double=0
    var status="Đang tải"
    var active=true
    var role:String?, saved:String?
}
final class Transfers:NSObject, ObservableObject, URLSessionDownloadDelegate, @unchecked Sendable {
    @Published var rows:[Download]=[] {
        didSet {UserDefaults.standard.set(try? JSONEncoder().encode(rows),forKey:"gp.jobs")}
    }
    static let shared=Transfers()
    var completion:(()->Void)?
    lazy var session:URLSession = {
        let config=URLSessionConfiguration.background(withIdentifier:"com.fastlick.play.v2.transfers")
        config.httpMaximumConnectionsPerHost=2
        config.sessionSendsLaunchEvents=true
        return URLSession(configuration:config,delegate:self,delegateQueue:.main)
    }()
    override init(){
        super.init()
        rows=(try? JSONDecoder().decode([Download].self,from:UserDefaults.standard.data(forKey:"gp.jobs") ?? Data())) ?? []
        _=session
    }
    func start(_ u:URL,_ game:Game,role:String?=nil) {
        let task=session.downloadTask(with:u)
        task.taskDescription=game.id
        rows.insert(Download(id:task.taskIdentifier,game:game.id,name:game.title+" · "+u.lastPathComponent,role:role),at:0)
        task.resume()
    }
    func control(_ row:Download,stop:Bool){
        session.getAllTasks { tasks in
            DispatchQueue.main.async {
                guard let task=tasks.first(where:{$0.taskIdentifier==row.id}),let i=self.rows.firstIndex(where:{$0.id==row.id}) else {return}
                if stop {task.cancel(); return}
                if task.state == .suspended {task.resume();self.rows[i].status="Đang tải"}
                else {task.suspend();self.rows[i].status="Tạm dừng"}
            }
        }
    }
    func urlSession(_ session:URLSession, downloadTask task:URLSessionDownloadTask,didWriteData bytesWritten:Int64,totalBytesWritten:Int64,totalBytesExpectedToWrite:Int64){
        guard let i=rows.firstIndex(where:{$0.id==task.taskIdentifier}) else {return}
        if totalBytesExpectedToWrite>0 && totalBytesWritten != bytesWritten && Double(totalBytesWritten)/Double(totalBytesExpectedToWrite)-rows[i].progress < 0.002 {return}
        rows[i].progress=totalBytesExpectedToWrite>0 ? min(1,Double(totalBytesWritten)/Double(totalBytesExpectedToWrite)):0
        rows[i].status=units(totalBytesWritten)+" / "+(totalBytesExpectedToWrite>0 ? units(totalBytesExpectedToWrite):"…")
        if totalBytesExpectedToWrite-totalBytesWritten>Disk.available() && Disk.available()>0 {task.cancel();rows[i].active=false;rows[i].status="Thiếu dung lượng"}
    }
    func urlSession(_ session:URLSession,downloadTask task:URLSessionDownloadTask,didFinishDownloadingTo file:URL){
        guard let i=rows.firstIndex(where:{$0.id==task.taskIdentifier}) else {return}
        rows[i].active=false
        do {
            guard let r=task.response as? HTTPURLResponse,(200...299).contains(r.statusCode),r.url?.scheme=="https",
                  !(r.mimeType ?? "").contains("html"), let name=r.suggestedFilename else {throw GPError.invalid("Cần mở trang tải trong Safari.")}
            let h=try FileHandle(forReadingFrom:file)
            defer {try? h.close()}
            let head=try h.read(upToCount:128) ?? Data()
            guard !head.isEmpty, !String(decoding:head,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines).hasPrefix("<"),
                  !name.lowercased().hasSuffix(".ipa") || head.starts(with:[80,75,3,4]) else {throw GPError.invalid("Máy chủ không trả đúng tệp.")}
            let ext=(name as NSString).pathExtension.lowercased()
            if rows[i].role=="IPA" && !Unpack.archives.contains(ext) {guard head.starts(with:[80,75,3,4]),name.lowercased().hasSuffix(".ipa") else {throw GPError.invalid("Cần tệp .ipa hợp lệ. Mở trang nguồn hoặc chọn tệp.")}}
            if rows[i].role != nil {
                guard Unpack.accepted.contains(ext) else {throw GPError.invalid("Loại tệp không hỗ trợ.")}
                if rows[i].role=="Data",ext=="ipa" {throw GPError.invalid("Liên kết Data trả IPA.")}
            }
            let target=try Disk.unique(Disk.dir(rows[i].game,"Downloads"),name)
            try Disk.fm.moveItem(at:file,to:target)
            rows[i].status="Đã lưu • "+name;rows[i].progress=1;rows[i].saved=name
        } catch {rows[i].status=error.localizedDescription}
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError error:Error?){
        if let e=error,let i=rows.firstIndex(where:{$0.id==task.taskIdentifier && $0.active}) {rows[i].active=false;rows[i].status=e.localizedDescription}
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession session:URLSession){completion?();completion=nil}
}
@MainActor final class Library:ObservableObject {
    static let shared=Library()
    @Published var importing:String?
    @Published var extracting=false
    @Published var games:[Game]=[]
    @Published var custom:[Game]=[] {
        didSet {UserDefaults.standard.set(try? JSONEncoder().encode(custom),forKey:"gp.custom")}
    }
    var all:[Game] {custom+games}
    func add(_ name:String) {
        let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty else {return}
        let id="local-"+UUID().uuidString
        custom.insert(Game(id:id,title:title,genre:"Cá nhân"),at:0)
        profiles[id,default:Profile()].favorite=true
    }
    @Published var profiles:[String:Profile]=[:] {
        didSet {UserDefaults.standard.set(try? JSONEncoder().encode(profiles),forKey:"gp.profiles")}
    }
    @Published var message:String?
    @Published var syncing=false
    @Published var selected=0
    @Published var source="Bản ngoại tuyến"
    var cache:URL {Disk.app.appendingPathComponent("library.json")}
    init(){
        custom=(try? JSONDecoder().decode([Game].self,from:UserDefaults.standard.data(forKey:"gp.custom") ?? Data())) ?? []
        profiles=(try? JSONDecoder().decode([String:Profile].self,from:UserDefaults.standard.data(forKey:"gp.profiles") ?? Data())) ?? [:]
        try? Disk.fm.createDirectory(at:Disk.home,withIntermediateDirectories:true)
        try? Disk.fm.createDirectory(at:Disk.app,withIntermediateDirectories:true)
        for url in [cache, Bundle.main.url(forResource:"catalog",withExtension:"json")].compactMap({$0}) {
            if let data=try? Data(contentsOf:url),let values=try? JSONDecoder().decode([Game].self,from:data),!values.isEmpty { games=values; break }
        }
    }
    func sync() async {
        guard !syncing else {return}
        syncing=true;defer{syncing=false}
        do {
            let (data,response)=try await URLSession.shared.data(for:URLRequest(url:Catalog.home,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:20))
            guard (response as? HTTPURLResponse)?.statusCode==200,response.url?.host==Catalog.home.host else {throw GPError.invalid("Nguồn không phản hồi")}
            let list=try await Task.detached {try Catalog.parse(String(decoding:data,as:UTF8.self))}.value
            try JSONEncoder().encode(list).write(to:cache,options:.atomic)
            games=list;source="Đã đồng bộ "+Date().formatted(date:.abbreviated,time:.shortened)
        } catch {source="Ngoại tuyến • "+error.localizedDescription}
    }
    func bind(_ u:URL,for game:Game)throws {
        let granted=u.startAccessingSecurityScopedResource()
        defer {if granted {u.stopAccessingSecurityScopedResource()}}
        profiles[game.id,default:Profile()].folder=try u.bookmarkData(options:.minimalBookmark,includingResourceValuesForKeys:nil,relativeTo:nil)
    }
    func linked(_ g:Game)throws->URL {
        var stale=false
        guard let d=profiles[g.id]?.folder else {throw GPError.invalid("Chọn thư mục trong Tệp.")}
        let url=try URL(resolvingBookmarkData:d,options:[],relativeTo:nil,bookmarkDataIsStale:&stale)
        guard !stale else {throw GPError.invalid("Chọn lại thư mục để cấp quyền.")}
        return url
    }
}

extension Library {
    func continueSetup(_ host:SharedModel) {
        guard UIApplication.shared.applicationState == .active, importing==nil,!extracting,host.selectedTab=="gp",host.appRequest==nil else {return}
        let queue=Transfers.shared
        for i in queue.rows.indices.reversed() {
            let job=queue.rows[i]
            guard let role=job.role,let name=job.saved,!job.active else {continue}
            let id=job.game
            do {
                try Disk.valid(name)
                let file=try Disk.dir(id,"Downloads").appendingPathComponent(name)
                let attrs=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.isDirectoryKey])
                if attrs.isRegularFile==true,attrs.isSymbolicLink != true,Unpack.archives.contains(file.pathExtension.lowercased()),role != "Expanded",role != "Documents" {
                    extracting=true
                    queue.rows[i].status="Đang giải nén…"
                    Task {
                        defer {extracting=false;continueSetup(host)}
                        do {
                            let (names,documents)=try await Task.detached(priority:.utility) {
                                try Unpack.extract(file,limit:Disk.available()-536870912)
                            }.value
                            if let j=queue.rows.firstIndex(where:{$0.id==job.id}) {
                                queue.rows[j].role=nil
                                queue.rows[j].status="Đã giải nén • Giữ bản gốc"
                            }
                            for n in names {
                                let ipa=n.lowercased().hasSuffix(".ipa")
                                let hold=ipa && role=="Data"
                                queue.rows.insert(Download(id:Int.random(in:Int.min ... -1),game:id,name:n,progress:1,status:hold ? "IPA trong Data • Nhập thủ công":"Đã giải nén",active:false,role:hold ? nil:(ipa ? "IPA":(documents ? "Documents":"Expanded")),saved:n),at:0)
                            }
                        } catch {
                            if let j=queue.rows.firstIndex(where:{$0.id==job.id}) {
                                queue.rows[j].role=nil
                                queue.rows[j].status=error.localizedDescription
                            }
                            message=error.localizedDescription
                        }
                    }
                    return
                }
                guard attrs.isRegularFile==true || (role != "IPA" && attrs.isDirectory==true),attrs.isSymbolicLink != true else {throw GPError.invalid("Tệp không hợp lệ")}
                if role=="IPA" {
                    guard file.pathExtension.lowercased()=="ipa" else {throw GPError.invalid("Sai loại IPA")}
                    queue.rows[i].role=nil
                    if !GPDevelopmentHost() || profiles[id]?.launchScheme != nil || profiles[id]?.shortcut==true {
                        queue.rows[i].status="Đã lưu IPA • Đang đọc liên kết"
                        profiles[id,default:Profile()].setup="IPA đã lưu. Cài game riêng rồi mở Cấu hình khởi chạy."
                        Task {
                            let options=(try? await Task.detached{try GPStandalone.scan(file)}.value) ?? []
                            profiles[id,default:Profile()].detectedSchemes=options
                            if let j=queue.rows.firstIndex(where:{$0.id==job.id}) {
                                queue.rows[j].status=options.isEmpty ? "Đã lưu IPA • Dùng Phím tắt":"Đã lưu IPA • Chọn liên kết trong Cấu hình khởi chạy"
                            }
                        }
                        continue
                    }
                    importing=id
                    profiles[id,default:Profile()].setup="Đang nhập IPA…"
                    host.appRequest = .gpInstall(file,id)
                    host.selectedTab="apps"
                    return
                }
                if !GPDevelopmentHost() || profiles[id]?.launchScheme != nil || profiles[id]?.shortcut==true {
                    queue.rows[i].role=nil
                    queue.rows[i].status="Đã lưu Data • Chép vào game cài riêng theo hướng dẫn của game"
                    continue
                }
                guard let p=profiles[id], !p.shortcut,let bid=p.guestID,
                      let app=host.apps.first(where:{ Launch.matches(path:p.route,identifier:bid,installedPath:$0.appInfo.relativeBundlePath,installedID:$0.appInfo.bundleIdentifier(),hidden:$0.appInfo.isHidden,locked:$0.appInfo.isLocked,needsJIT:$0.uiIsJITNeeded) }) else {
                    queue.rows[i].status="Data đang chờ gán IPA"
                    continue
                }
                guard !queue.rows.contains(where:{$0.game==id && $0.role=="IPA" && ($0.active || $0.saved != nil)}) else {continue}
                queue.rows[i].role=nil
                let known=PackagePlan.target(name,id:bid)
                guard known != nil || p.dataDir != nil || role=="Documents" else {
                    queue.rows[i].role=role
                    queue.rows[i].status="Chọn đường dẫn Data trong Cài nhanh"
                    continue
                }
                let target=known ?? name
                guard !app.isAppRunning else {throw GPError.invalid("Đóng game rồi thử gắn Data lại.")}
                app.gpPrepareContainer()
                guard let c=app.uiSelectedContainer,c.storageBookMark==nil,c.appIdentifier==bid,
                      UUID(uuidString:c.folderName) != nil else {throw GPError.invalid("Hãy chọn vùng dữ liệu nội bộ của game.")}
                let root=c.containerURL
                let docs=root.appendingPathComponent("Documents",isDirectory:true)
                guard root.resolvingSymlinksInPath().deletingLastPathComponent().standardizedFileURL.path == (c.isShared ? LCPath.lcGroupDataPath : LCPath.dataPath).resolvingSymlinksInPath().standardizedFileURL.path else {throw GPError.invalid("Đường dẫn không hợp lệ.")}
                try Disk.fm.createDirectory(at:docs,withIntermediateDirectories:true)
                guard docs.resolvingSymlinksInPath().path==root.resolvingSymlinksInPath().appendingPathComponent("Documents").path else {throw GPError.invalid("Thư mục liên kết không được hỗ trợ.")}
                var folder=docs
                if known==nil,let path=p.dataDir {
                    for component in path.split(separator:"/") {
                        try Disk.valid(String(component))
                        let next=folder.appendingPathComponent(String(component))
                        guard next.resolvingSymlinksInPath().path==folder.resolvingSymlinksInPath().appendingPathComponent(String(component)).path else {throw GPError.invalid("Đường dẫn liên kết.")}
                        try Disk.fm.createDirectory(at:next,withIntermediateDirectories:true)
                        folder=next
                    }
                }
                let location="Documents/"+(known==nil && !(p.dataDir ?? "").isEmpty ? (p.dataDir ?? "")+"/":"")+target
                let dest=try Disk.unique(folder,target)
                try Disk.fm.moveItem(at:file,to:dest)
                profiles[id]?.dataLocation=location
                profiles[id]?.dataContainer=c.folderName
                profiles[id]?.setup="Đã gắn Data"
                queue.rows[i].status="Đã chuyển vào "+location
                queue.rows[i].saved=nil
            } catch {
                queue.rows[i].role=nil
                queue.rows[i].status=error.localizedDescription
                profiles[id,default:Profile()].setup=error.localizedDescription
            }
        }
    }
    func installed(_ game:String,_ model:LCAppModel?,_ host:SharedModel) {
        importing=nil
        if let m=model,!m.appInfo.isHidden,!m.appInfo.isLocked,!m.uiIsJITNeeded,
           let bid=m.appInfo.bundleIdentifier(),let path=m.appInfo.relativeBundlePath {
            var p=profiles[game] ?? Profile()
            if p.route != path || p.guestID != bid {p.dataLocation=nil;p.dataContainer=nil}
            p.route=path;p.guestID=bid;p.favorite=true;p.shortcut=false;p.setup="Đã liên kết IPA"
            profiles[game]=p
            host.selectedTab="gp"
            continueSetup(host)
        } else {
            profiles[game,default:Profile()].setup="Chưa liên kết IPA. Kiểm tra ký JIT-less và kho IPA."
            for i in Transfers.shared.rows.indices where Transfers.shared.rows[i].game==game && Transfers.shared.rows[i].role=="Data" {Transfers.shared.rows[i].role=nil}
        }
    }
    func queueFiles(_ files:[URL],game:Game,host:SharedModel,expected:String?=nil) {
        Task {
            do {
                let items=try await Task.detached { () throws -> [String] in
                    var names=[String]()
                    let folder=try Disk.dir(game.id,"Downloads")
                    for u in files {
                        let grant=u.startAccessingSecurityScopedResource()
                        defer {if grant {u.stopAccessingSecurityScopedResource()}}
                        let name=u.lastPathComponent
                        guard Unpack.accepted.contains(u.pathExtension.lowercased()) || (u.deletingLastPathComponent().standardizedFileURL.path==folder.standardizedFileURL.path && u.hasDirectoryPath) else {throw GPError.invalid("Chọn IPA, Data, ZIP hoặc RAR.")}
                        let dest=folder.appendingPathComponent(name)
                        if dest.standardizedFileURL != u.standardizedFileURL {
                            try Disk.duplicate(u,to:Disk.unique(folder,name))
                        }
                        names.append(name)
                    }
                    return names
                }.value
                for name in items {
                    let role=name.lowercased().hasSuffix(".ipa") ? "IPA":(Unpack.archives.contains((name as NSString).pathExtension.lowercased()) ? (expected=="Data" ? "Data":"Package"):"Data")
                    Transfers.shared.rows.insert(Download(id:Int.random(in:Int.min ... -1),game:game.id,name:game.title+" · "+name,progress:1,status:"Đã nhập tệp",active:false,role:role,saved:name),at:0)
                }
                continueSetup(host)
            } catch {message=error.localizedDescription}
        }
    }
}
