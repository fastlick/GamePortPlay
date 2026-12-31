import SwiftUI
import CryptoKit
import UniformTypeIdentifiers
import LocalAuthentication

struct GPTransferIndex:Codable {
    struct File:Codable {let path:String;let hash:Data;let executable:Bool}
    var roots:[String]
    var profiles:[String:Profile]
    var custom:[Game]
    var entries=[File]()
    static let filename="GamePort-transfer-v1.json"
    static let fm=FileManager.default
    static func location(_ base:URL,_ relative:String)throws->URL {
        var u=base
        for c in relative.components(separatedBy:"/"){
            guard !c.isEmpty,c != ".",c != "..",!c.contains("\\"),!c.utf8.contains(0) else {throw GPError.invalid("Đường dẫn không hợp lệ.")}
            u=u.appendingPathComponent(c)
            if (try? fm.destinationOfSymbolicLink(atPath:u.path)) != nil {throw GPError.invalid("Không hỗ trợ liên kết • "+c)}
        }
        return u
    }
    static func digest(_ u:URL)throws->Data {
        guard try u.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile==true else {throw GPError.invalid("Tệp không hợp lệ.")}
        let handle=try FileHandle(forReadingFrom:u)
        defer {try? handle.close()}
        var sha=SHA256()
        while let block=try handle.read(upToCount:1048576),!block.isEmpty {sha.update(data:block)}
        return Data(sha.finalize())
    }
    func prepare(_ base:URL)throws->Int {
        var list=self
        for root in roots {
            let dir=try Self.location(base,root).resolvingSymlinksInPath()
            guard Self.fm.fileExists(atPath:dir.path) else {throw GPError.invalid("Thiếu "+root)}
            var error:Error?
            guard let files=Self.fm.enumerator(at:dir,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[],errorHandler:{_,e in error=e;return false}) else {throw GPError.invalid("Không đọc được "+root)}
            for case let u as URL in files {
                let v=try u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
                if v.isSymbolicLink==true {throw GPError.invalid("Liên kết không được hỗ trợ • "+u.lastPathComponent)}
                if v.isDirectory==true {continue}
                let parts=u.resolvingSymlinksInPath().pathComponents
                guard parts.starts(with:dir.pathComponents) else {throw GPError.invalid("Tệp nằm ngoài thư mục nguồn.")}
                let rel=root+"/"+parts.dropFirst(dir.pathComponents.count).joined(separator:"/")
                let mode=(try Self.fm.attributesOfItem(atPath:u.path)[.posixPermissions] as? NSNumber)?.intValue ?? 0
                list.entries.append(File(path:rel,hash:try Self.digest(u),executable:mode & 0o111 != 0))
            }
            if let error {throw error}
        }
        let bytes=try JSONEncoder().encode(list)
        guard bytes.count<=64*1024*1024 else {throw GPError.invalid("Danh sách tệp quá lớn.")}
        try bytes.write(to:base.appendingPathComponent(Self.filename),options:.atomic)
        return list.entries.count
    }
    static func restore(_ source:URL,_ base:URL)throws->Self {
        let index=try location(source,filename)
        guard (try index.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=64*1024*1024 else {throw GPError.invalid("Danh sách tệp quá lớn.")}
        var list=try JSONDecoder().decode(Self.self,from:Data(contentsOf:index))
        guard !list.roots.isEmpty,list.custom.allSatisfy({Catalog.validID($0.id) && $0.id.hasPrefix("local-")}),Set(list.custom.map{$0.id}).count==list.custom.count else {throw GPError.invalid("Danh sách game không hợp lệ.")}
        let stage=base.appendingPathComponent(".gp-transfer-"+UUID().uuidString)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:stage)}
        var moves=[(URL,URL)]()
        for root in list.roots {
            let parts=root.components(separatedBy:"/")
            let name=parts.last ?? ""
            try Disk.valid(name)
            guard (parts.count==2 && parts[0]=="Applications" && name.hasSuffix(".app")) ||
                  (parts.count==3 && root.hasPrefix("Data/Application/") && UUID(uuidString:name) != nil) ||
                  (parts.count==2 && parts[0]=="GamePort" && Catalog.validID(name)) else {throw GPError.invalid("Thư mục không được phép.")}
            let dest=try location(base,root)
            guard !fm.fileExists(atPath:dest.path) else {throw GPError.invalid("Đã có "+root+". Không ghi đè.")}
            let temp=try location(stage,root)
            try fm.createDirectory(at:temp,withIntermediateDirectories:true)
            moves.append((temp,dest))
        }
        for e in list.entries {
            guard list.roots.contains(where:{e.path.hasPrefix($0+"/")}) else {throw GPError.invalid("Tệp ngoài danh sách.")}
            let src=try location(source,e.path),dest=try location(stage,e.path)
            guard try src.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile==true else {throw GPError.invalid("Không đọc được "+e.path)}
            try fm.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true)
            try fm.copyItem(at:src,to:dest)
            guard try digest(dest)==e.hash else {throw GPError.invalid("Tệp đã thay đổi. Chuẩn bị lại trên máy nguồn.")}
            try fm.setAttributes([.posixPermissions:e.executable ? 0o755:0o644],ofItemAtPath:dest.path)
        }
        var done=[(URL,URL)]()
        do {
            for (tmp,dest) in moves {
                try fm.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true)
                try fm.moveItem(at:tmp,to:dest)
                done.append((tmp,dest))
            }
        } catch {
            for (tmp,dest) in done.reversed(){try? fm.moveItem(at:dest,to:tmp)}
            throw error
        }
        list.profiles=list.profiles.filter{Catalog.validID($0.key)}.mapValues{p in
            var item=p;item.folder=nil;item.launchScheme=nil;item.detectedSchemes=nil
            if p.shortcut || !list.roots.contains("Applications/"+p.route){item.route="";item.guestID=nil;item.shortcut=false}
            return item
        }
        return list
    }
}

struct GPMoveView:View {
    @EnvironmentObject var model:SharedModel
    @State private var busy=false
    @State private var picker=false
    @State private var confirm=false
    @State private var status=""
    var body:some View {
        Form {
            Section("1 • Bản cũ"){
                Text("Đóng game, dừng tải và giữ màn hình mở. Tạo danh sách kiểm tra trong Documents. Không xóa bản cũ và không thay đổi tệp trong lúc chuyển.")
                Button("Chuẩn bị chuyển dữ liệu"){run(nil)}
                Button("Xóa danh sách kiểm tra",role:.destructive){
                    do {try FileManager.default.removeItem(at:LCPath.docPath.appendingPathComponent(GPTransferIndex.filename));status="Đã xóa danh sách, giữ nguyên game."}catch{status=error.localizedDescription}
                }
            }
            Section("2 • Bản mới"){
                Text("Chỉ chọn thư mục gốc của GamePort Play cũ do bạn quản lý trong Trên iPhone. Dữ liệu gồm mã game và có thể có thông tin tài khoản. Không nhập thư mục của người khác.")
                Button("Chọn thư mục bản cũ"){confirm=true}
            }
            Section {
                Text("Chuyển game nội bộ không khóa và không ẩn, vùng Data nội bộ, kho GamePort và cấu hình. Không chuyển Keychain, vùng chia sẻ, thư mục ngoài hay tweak. Cần đủ chỗ cho bản sao. Tệp trùng sẽ dừng quá trình.")
                if !status.isEmpty {Text(status).bold()}
                if busy {ProgressView()}
            }
        }.navigationTitle("Chuyển game và Data").disabled(busy).navigationBarBackButtonHidden(busy)
        .confirmationDialog("Chỉ nhập game do bạn tin cậy. Tiếp tục?",isPresented:$confirm,titleVisibility:.visible){
            Button("Chọn thư mục"){picker=true}
        }
        .fileImporter(isPresented:$picker,allowedContentTypes:[.folder]){result in
            if case .success(let url)=result {run(url)}
        }
    }
    func run(_ source:URL?){
        let lib=Library.shared
        guard !model.apps.contains(where:{$0.isAppRunning}),lib.importing==nil,!lib.extracting,!Transfers.shared.rows.contains(where:{$0.active}) else {status="Đóng game và hoàn tất các lượt tải trước.";return}
        busy=true
        status="Đang kiểm tra dữ liệu…"
        let base=LCPath.docPath
        Task {
            let old=UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled=true
            defer {busy=false;UIApplication.shared.isIdleTimerDisabled=old}
            do {
                guard try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Xác nhận chuyển game và dữ liệu") else {throw GPError.invalid("Chưa xác thực.")}
                if let source {
                    let scoped=source.startAccessingSecurityScopedResource()
                    defer {if scoped {source.stopAccessingSecurityScopedResource()}}
                    let list=try await Task.detached(priority:.userInitiated){try GPTransferIndex.restore(source,base)}.value
                    lib.profiles.merge(list.profiles){existing,_ in existing}
                    let ids=Set(lib.custom.map{$0.id})
                    lib.custom.append(contentsOf:list.custom.filter{!ids.contains($0.id)})
                    status="Đã kiểm tra và chuyển "+String(list.entries.count)+" tệp. Đóng hẳn rồi mở lại bản mới, nhập chứng chỉ và ký lại game."
                } else {
                    var roots=Set<String>()
                    for app in model.apps where !app.appInfo.isHidden && !app.appInfo.isLocked && !app.uiIsShared {
                        guard let path=app.appInfo.relativeBundlePath,path.hasSuffix(".app") else {continue}
                        try Disk.valid(path)
                        roots.insert("Applications/"+path)
                        for c in app.uiContainers where !c.isShared && c.storageBookMark==nil && UUID(uuidString:c.folderName) != nil {
                            roots.insert("Data/Application/"+c.folderName)
                        }
                    }
                    for e in try Disk.entries(Disk.home) where e.directory && Catalog.validID(e.url.lastPathComponent){roots.insert("GamePort/"+e.url.lastPathComponent)}
                    guard !roots.isEmpty else {throw GPError.invalid("Không có game hoặc dữ liệu nội bộ để chuyển.")}
                    let list=GPTransferIndex(roots:roots.sorted(),profiles:lib.profiles.mapValues{p in var v=p;v.folder=nil;return v},custom:lib.custom)
                    let count=try await Task.detached(priority:.userInitiated){try list.prepare(base)}.value
                    status="Đã lập danh sách "+String(count)+" tệp. Mở bản mới và chọn thư mục bản cũ."
                }
            }catch {status=error.localizedDescription}
        }
    }
}
