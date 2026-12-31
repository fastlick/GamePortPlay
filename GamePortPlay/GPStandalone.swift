import Foundation

enum GPStandalone {
    static func scan(_ url:URL)throws->[String] {
        let bad=GPError.invalid("Không tìm thấy Info.plist hợp lệ trong IPA.")
        let granted=url.startAccessingSecurityScopedResource()
        defer {if granted {url.stopAccessingSecurityScopedResource()}}
        guard url.pathExtension.lowercased()=="ipa",let a=archive_read_new() else {throw bad}
        defer {archive_read_free(a)}
        archive_read_support_format_zip(a)
        guard archive_read_open_filename(a,url.path,131072)==0 else {throw bad}
        var entry:OpaquePointer?
        for _ in 0..<100000 {
            guard archive_read_next_header(a,&entry)==0,let e=entry,let c=archive_entry_pathname_utf8(e) else {throw bad}
            let path=String(cString:c).split(separator:"/")
            guard path.count==3,path[0]=="Payload",path[1].hasSuffix(".app"),path[2]=="Info.plist" else {continue}
            guard archive_entry_size(e)<=2097152,archive_entry_symlink(e)==nil,archive_entry_hardlink(e)==nil else {throw bad}
            var bytes=Data()
            var chunk=[UInt8](repeating:0,count:32768)
            while true {
                let n=chunk.withUnsafeMutableBytes{archive_read_data(a,$0.baseAddress,$0.count)}
                guard n>=0,bytes.count+n<=2097152 else {throw bad}
                if n==0 {return try GPLink.schemes(bytes)}
                bytes.append(contentsOf:chunk.prefix(n))
            }
        }
        throw bad
    }
}
