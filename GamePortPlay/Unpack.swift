import Foundation

enum Unpack {
    static let archives=["zip","rar"]
    static let accepted=["ipa","iso","img","bin","pak","obb","romfs","dat"]+archives
    static func extract(_ source:URL, limit:Int64) throws -> (names:[String],documents:Bool) {
        let bad=GPError.invalid("Gói lỗi, không an toàn hoặc cần giải nén thủ công.")
        let full=GPError.invalid("Không đủ dung lượng giải nén.")
        let fm=FileManager.default
        let root=source.deletingLastPathComponent()
        let stage=root.appendingPathComponent(".gp-"+UUID().uuidString)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:stage)}
        guard let a=archive_read_new() else {throw bad}
        defer {archive_read_free(a)}
        archive_read_support_format_zip(a)
        archive_read_support_format_rar(a)
        archive_read_support_format_rar5(a)
        guard archive_read_open_filename(a,source.path,131072)==0 else {throw bad}
        var entry:OpaquePointer?
        var count=0,remaining=min(limit,96*1024*1024*1024)
        var buffer=[UInt8](repeating:0,count:262144)
        var paths=[String]()
        while true {
            let result=archive_read_next_header(a,&entry)
            if result==1 {break}
            count+=1
            guard result==0,count<=50000,let e=entry,archive_entry_symlink(e)==nil,
                  archive_entry_hardlink(e)==nil,let c=archive_entry_pathname_utf8(e),
                  let path=String(validatingUTF8:c),!path.hasPrefix("/"),!path.contains("\\"),!path.contains(":"),
                  path.utf8.count<900 else {throw bad}
            let components=path.split(separator:"/").map(String.init)
            guard !components.isEmpty,components.count<=32,!components.contains("..") else {throw bad}
            if components.first=="__MACOSX" || components.last==".DS_Store" {continue}
            let parts=components.filter{$0 != "."}
            if parts.isEmpty {continue}
            for part in parts {try Disk.valid(part)}
            let relative=parts.joined(separator:"/")
            let file=stage.appendingPathComponent(relative)
            let type=Int(archive_entry_filetype(e))
            if type==0o040000 {continue}
            guard type==0o100000 else {throw bad}
            guard archive_entry_size(e)<=remaining else {throw full}
            try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            guard !fm.fileExists(atPath:file.path),fm.createFile(atPath:file.path,contents:nil) else {throw bad}
            let out=try FileHandle(forWritingTo:file)
            defer {try? out.close()}
            while true {
                let n=buffer.withUnsafeMutableBytes{archive_read_data(a,$0.baseAddress,$0.count)}
                guard n>=0 else {throw bad}
                if n==0 {break}
                remaining-=Int64(n)
                guard remaining>=0 else {throw full}
                try out.write(contentsOf:Data(buffer.prefix(n)))
            }
            paths.append(relative)
        }
        guard !paths.isEmpty else {throw bad}
        // Preserve directory layout for multi-file game data. Never run an IPA embedded in Data.
        var moves=[(URL,URL)]()
        let ipas=paths.filter{$0.lowercased().hasSuffix(".ipa")}
        guard ipas.count<=1 else {throw bad}
        let others=paths.filter{!ipas.contains($0)}
        for p in ipas {
            let u=stage.appendingPathComponent(p)
            moves.append((u,try Disk.unique(root,u.lastPathComponent)))
        }
        let documents = !others.isEmpty && others.allSatisfy{$0.hasPrefix("Documents/")}
        if others.count==1,(!documents || others.first?.split(separator:"/").count==2),let p=others.first,accepted.contains((p as NSString).pathExtension.lowercased()),!archives.contains((p as NSString).pathExtension.lowercased()) {
            let u=stage.appendingPathComponent(p)
            moves.append((u,try Disk.unique(root,u.lastPathComponent)))
        } else if !others.isEmpty {
            let base=documents ? stage.appendingPathComponent("Documents"):stage
            let names=Set(others.map{$0.split(separator:"/")[base==stage ? 0:1]})
            for part in names {
                let name=String(part)
                moves.append((base.appendingPathComponent(name),try Disk.unique(root,name)))
            }
        }
        // Keep the persisted transfer list bounded even for flat archives.
        guard moves.count<=128 else {throw GPError.invalid("Quá nhiều mục cấp đầu. Giải nén thủ công.")}
        var done=[(URL,URL)]()
        do {
            for pair in moves {
                try fm.moveItem(at:pair.0,to:pair.1)
                done.append(pair)
            }
        } catch {
            for pair in done.reversed(){try? fm.moveItem(at:pair.1,to:pair.0)}
            throw error
        }
        return (moves.map{$0.1.lastPathComponent},documents)
    }
}
