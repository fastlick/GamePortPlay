import Foundation

struct GPInspect:Identifiable {
    let id=UUID()
    let title:String,bundle:String,executable:String,minimum:String,format:String
    let web:Bool
    let frameworks:Int
    let links:[String]
    static func format(_ bytes:Data)->String {
        let b=Array(bytes.prefix(16))
        guard b.count==16 else {return "Không xác định"}
        if b.starts(with:[0xcf,0xfa,0xed,0xfe]) {
            let cpu=b[4...7].elementsEqual([12,0,0,1]) ? "ARM64":"64-bit"
            return "Mach-O "+cpu+(b[12...15].elementsEqual([2,0,0,0]) ? " • executable":"")
        }
        if b.starts(with:[0xca,0xfe,0xba,0xbe]) || b.starts(with:[0xca,0xfe,0xba,0xbf]) {return "Universal • nhiều kiến trúc"}
        return "Không xác định"
    }
    static func read(_ url:URL)throws->Self {
        let grant=url.startAccessingSecurityScopedResource()
        defer {if grant {url.stopAccessingSecurityScopedResource()}}
        guard url.pathExtension.lowercased()=="ipa" else {throw GPError.invalid("Chọn tệp IPA đã tải về máy.")}
        let bad=GPError.invalid("Không đọc được cấu trúc IPA hoặc thiếu tệp thực thi.")
        var info:Data?,app="",web=false,frameworks=Set<String>(),headers=[String:Data]()
        guard let a=archive_read_new() else {throw bad}
        defer {archive_read_free(a)}
        archive_read_support_format_zip(a)
        guard archive_read_open_filename(a,url.path,131072)==0 else {throw bad}
        var entry:OpaquePointer?,total=0
        while true {
            try Task.checkCancellation()
            let status=archive_read_next_header(a,&entry)
            if status==1 {break}
            total+=1
            guard total<=300000,status==0,let e=entry,let c=archive_entry_pathname_utf8(e) else {throw bad}
            let parts=String(cString:c).components(separatedBy:"/")
            guard parts.count>=3,parts[0]=="Payload",parts[1].hasSuffix(".app") else {continue}
            if app.isEmpty {app=parts[1]}
            guard parts[1]==app else {throw bad}
            if parts.count==4,["www","public"].contains(parts[2]),parts[3]=="index.html" {web=true}
            if parts.count>=4,parts[2]=="Frameworks",parts[3].hasSuffix(".framework") || parts[3].hasSuffix(".dylib") {frameworks.insert(parts[3])}
            guard parts.count==3,Int(archive_entry_filetype(e))==0o100000 else {continue}
            let key=parts[2]
            if key=="Info.plist" {
                guard info==nil,archive_entry_size(e)<=2097152 else {throw bad}
                var data=Data(),buf=[UInt8](repeating:0,count:65536)
                while true {
                    let n=buf.withUnsafeMutableBytes{archive_read_data(a,$0.baseAddress,$0.count)}
                    guard n>=0,data.count+n<=2097152 else {throw bad}
                    if n==0 {break}
                    data.append(contentsOf:buf.prefix(n))
                }
                info=data
            } else {
                guard headers.count<30000,headers[key]==nil,key.utf8.count<512 else {throw bad}
                var b=[UInt8](repeating:0,count:16)
                let n=b.withUnsafeMutableBytes{archive_read_data(a,$0.baseAddress,$0.count)}
                guard n>=0 else {throw bad}
                headers[key]=Data(b.prefix(n))
            }
        }
        guard let info,let plist=try PropertyListSerialization.propertyList(from:info,format:nil) as? [String:Any],
              let bundle=plist["CFBundleIdentifier"] as? String,let exe=plist["CFBundleExecutable"] as? String,
              let bytes=headers[exe] else {throw bad}
        return GPInspect(title:plist["CFBundleDisplayName"] as? String ?? app,bundle:bundle,executable:exe,minimum:plist["MinimumOSVersion"] as? String ?? "Không rõ",format:format(bytes),web:web,frameworks:frameworks.count,links:try GPLink.schemes(info))
    }
}
