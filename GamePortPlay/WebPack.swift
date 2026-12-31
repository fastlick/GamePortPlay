import Foundation

struct WebPack:Codable,Identifiable {
    let id:UUID
    let title:String
    let bundle:String
    let count:Int
    static var root:URL {FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("PlayableWeb")}
    var folder:URL {Self.root.appendingPathComponent(id.uuidString)}
    static func library()->[WebPack] {
        let dirs=(try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []
        return dirs.compactMap{dir -> WebPack? in
            guard let data=try? Data(contentsOf:dir.appendingPathComponent("meta.json")),let item=try? JSONDecoder().decode(WebPack.self,from:data),item.id.uuidString==dir.lastPathComponent else {return nil}
            return item
        }.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}
    }
    static func unpack(_ input:URL,into base:URL,limit:Int64=2147483648)throws->WebPack {
        let fm=FileManager.default
        let access=input.startAccessingSecurityScopedResource()
        defer {if access {input.stopAccessingSecurityScopedResource()}}
        let bad=GPError.invalid("IPA không hợp lệ, có liên kết hoặc đường dẫn không an toàn.")
        guard input.pathExtension.lowercased()=="ipa",let a=archive_read_new() else {throw bad}
        defer {archive_read_free(a)}
        archive_read_support_format_zip(a)
        guard archive_read_open_filename(a,input.path,131072)==0 else {throw bad}
        let id=UUID()
        let stage=base.appendingPathComponent("."+id.uuidString)
        try fm.createDirectory(at:stage,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:stage)}
        var app="",title="",bundle="",count=0,files=0,left=limit
        var buffer=[UInt8](repeating:0,count:131072)
        var e:OpaquePointer?
        while true {
            let result=archive_read_next_header(a,&e)
            if result==1 {break}
            count+=1
            guard result==0,count<=80000,let entry=e,let c=archive_entry_pathname_utf8(entry),let name=String(validatingUTF8:c) else {throw bad}
            let path=name.components(separatedBy:"/")
            guard path.count>=3,path[0]=="Payload",path[1].hasSuffix(".app") else {continue}
            if app.isEmpty {app=path[1]}
            guard app==path[1] else {throw bad}
            if Int(archive_entry_filetype(entry))==0o040000 {continue}
            let info=path.count==3 && path[2]=="Info.plist"
            guard info || (path.count>=4 && ["www","public"].contains(path[2])) else {continue}
            guard !name.contains("\\"),!name.contains(":"),name.utf8.count<1000,path.count<=40,
                  !path.contains(where:{$0.isEmpty || $0=="." || $0==".."}),
                  archive_entry_symlink(entry)==nil,archive_entry_hardlink(entry)==nil,
                  Int(archive_entry_filetype(entry))==0o100000 else {throw bad}
            let ext=(name as NSString).pathExtension.lowercased()
            if ["dylib","mobileprovision","p12","pfx","ipa","so","exe","mobileconfig"].contains(ext) {continue}
            let url=stage.appendingPathComponent(path.dropFirst(2).joined(separator:"/"))
            try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            guard !fm.fileExists(atPath:url.path),fm.createFile(atPath:url.path,contents:nil) else {throw bad}
            let handle=try FileHandle(forWritingTo:url)
            defer {try? handle.close()}
            var size=0
            while true {
                let n=buffer.withUnsafeMutableBytes{archive_read_data(a,$0.baseAddress,$0.count)}
                guard n>=0 else {throw bad}
                if n==0 {break}
                size+=n;left-=Int64(n)
                guard left>=0,(!info || size<=2097152) else {throw GPError.invalid("Gói vượt giới hạn 2 GiB hoặc Info.plist quá lớn.")}
                try handle.write(contentsOf:Data(buffer.prefix(n)))
            }
            if info {
                guard let obj=try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as? [String:Any],
                      let bid=obj["CFBundleIdentifier"] as? String,!bid.isEmpty else {throw bad}
                bundle=bid
                title=obj["CFBundleDisplayName"] as? String ?? obj["CFBundleName"] as? String ?? bid
            } else {files+=1}
        }
        guard !bundle.isEmpty else {throw bad}
        guard let selected=["www","public"].first(where:{((try? stage.appendingPathComponent($0+"/index.html").resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)>0}) else {
            throw GPError.invalid("Không có www/index.html hoặc public/index.html. IPA native cần cài riêng hoặc LiveContainer tương thích.")
        }
        let pack=WebPack(id:id,title:String(title.prefix(100)),bundle:bundle,count:files)
        let ready=stage.appendingPathComponent("ready")
        try fm.createDirectory(at:ready,withIntermediateDirectories:false)
        try fm.moveItem(at:stage.appendingPathComponent(selected),to:ready.appendingPathComponent("site"))
        try JSONEncoder().encode(pack).write(to:ready.appendingPathComponent("meta.json"))
        try fm.moveItem(at:ready,to:base.appendingPathComponent(id.uuidString))
        return pack
    }
}
