import Foundation

enum GPError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { switch self { case .invalid(let message): return message } }
}

struct Resource: Codable, Hashable {
    let label: String
    let href: String
    var url: URL? { Catalog.web(href) }
}
struct Game: Codable, Identifiable, Hashable {
    let id, title: String
    var genre, size, summary, img: String?
    var actions: [Resource]?
}
enum Catalog {
    static let home = URL(string:"https://fastlick.github.io/gameport/")!
    static func web(_ value:String) -> URL? {
        guard !value.isEmpty, let u = URL(string:value, relativeTo:home)?.absoluteURL,
              u.scheme == "https", u.host != nil, u.user == nil, u.password == nil else { return nil }
        return u
    }
    // Read a literal array only. Never evaluate web scripts.
    static func parse(_ html:String) throws -> [Game] {
        let bad = GPError.invalid("Không đọc được danh mục. Đã giữ bản cũ.")
        guard html.utf8.count <= 8_000_000, let start = html.range(of:"const ITEMS = [") else { throw bad }
        let b = Array(html[start.upperBound...].utf8)
        var i = 0, depth = 1, out:[UInt8] = [91]
        func alpha(_ c:UInt8)->Bool { (65...90).contains(c) || (97...122).contains(c) || c == 95 }
        while i < b.count && depth > 0 {
            let c = b[i]; i += 1
            if c == 39 || c == 34 {
                out.append(34)
                var ended = false
                while i < b.count {
                    let a=b[i]; i+=1
                    if a == c {ended=true; break}
                    if a == 92 {
                        guard i<b.count else {throw bad}
                        if b[i] != 39 {out.append(92)}
                        out.append(b[i]); i+=1
                    } else {
                        if a == 34 {out.append(92)}
                        out.append(a)
                    }
                }
                guard ended else {throw bad}
                out.append(34)
            } else if alpha(c) {
                let p=i-1
                while i<b.count && (alpha(b[i]) || (48...57).contains(b[i])) {i+=1}
                var j=i
                while j<b.count && [32,9,10,13].contains(b[j]) {j+=1}
                let key=j<b.count && b[j]==58
                if key {out.append(34)}
                out += b[p..<i]
                if key {out.append(34)}
            } else {
                if c == 91 || c == 123 { depth+=1 }
                if c == 93 || c == 125 { depth-=1 }
                guard depth < 24 else {throw bad}
                out.append(c)
            }
        }
        guard depth==0, let rows=try JSONSerialization.jsonObject(with:Data(out)) as? [[String:Any]] else {throw bad}
        let games=try rows.filter { ["games","online"].contains($0["category"] as? String ?? "") }.map {
            try JSONDecoder().decode(Game.self,from:JSONSerialization.data(withJSONObject:$0))
        }
        guard !games.isEmpty, Set(games.map(\.id)).count==games.count,
              games.allSatisfy({ validID($0.id) && !$0.title.isEmpty }) else {throw bad}
        return games
    }
    static func validID(_ id:String)->Bool {
        id.range(of:"^[A-Za-z0-9_-]{1,140}$",options:.regularExpression) != nil && !id.contains("\n")
    }
}

enum Launch {
    static func shortcut(_ input:String) -> URL? {
        let name=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count<2048 else {return nil}
        var u=URLComponents()
        u.scheme="shortcuts";u.host="run-shortcut"
        u.queryItems=[URLQueryItem(name:"name",value:name)]
        return u.url
    }
    static func matches(path:String, identifier:String, installedPath:String?, installedID:String?, hidden:Bool, locked:Bool, needsJIT:Bool)->Bool {
        !hidden && !locked && !needsJIT && !identifier.isEmpty &&
        path.hasSuffix(".app") && !path.contains("/") && !path.contains("..") &&
        path==installedPath && identifier==installedID
    }
}
enum Check {
    static func run() throws {
        func allowed(_ path:String="First.app", _ id:String="test.one", _ hidden:Bool=false, _ locked:Bool=false, _ jit:Bool=false)->Bool {
            Launch.matches(path:"First.app",identifier:"test.one",installedPath:path,installedID:id,hidden:hidden,locked:locked,needsJIT:jit)
        }
        guard allowed(),!allowed("Second.app","test.two"),!allowed("First.app","test.two"),
              !allowed("Second.app"),!allowed("First.app","test.one",true),
              !allowed("First.app","test.one",false,true),!allowed("First.app","test.one",false,false,true),
              Launch.shortcut("Demo")?.host=="run-shortcut",
              Catalog.web("javascript:alert()")==nil, !Catalog.validID("../foo"),
              (try? Catalog.parse("const ITEMS = [alert(1)]")) == nil else {throw GPError.invalid("Core test failed")}
    }
}

enum PackagePlan {
    static func target(_ name:String, id:String) -> String? {
        guard !name.contains("/"), !name.contains("\\"), !name.hasPrefix("."), name.utf8.count<220 else {return nil}
        let suffix=(name as NSString).pathExtension.lowercased()
        if suffix=="img" && id.hasPrefix("org.nxnative.") {return "romfs.img"}
        if suffix=="iso" {
            if id=="com.portlibrary.localdisc" {return "Local Disc.iso"}
            if id=="org.tasm2recomp.ios" {return "The Amazing Spider-Man 2.iso"}
        }
        return nil
    }
    static func role(_ label:String) -> String? {
        let s=label.lowercased()
        if s.contains("ipa") {return "IPA"}
        if s.contains("data") || s.contains("iso") || s.contains("romfs") {return "Data"}
        return nil
    }
    static func download(_ u:URL)->URL {
        if u.host=="drive.google.com",u.pathComponents.count>=5,Array(u.pathComponents.prefix(3))==["/","file","d"], Catalog.validID(u.pathComponents[3]),
           let direct=URL(string:"https://drive.usercontent.google.com/uc?export=download&id="+u.pathComponents[3]) {return direct}
        return u
    }
}

enum GPLink {
    static func url(_ value:String)->URL? {
        let scheme=value.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard scheme.range(of:"^[a-z][a-z0-9+.-]{1,95}$",options:.regularExpression) != nil,
              !scheme.hasPrefix("itms"),!scheme.hasPrefix("livecontainer"),!scheme.hasPrefix("x-apple"),
              !["file","mailto","tel","sms","javascript","data","blob","http","https","shortcuts","workflow","prefs","app-prefs","facetime","facetime-audio","ssh","ftp","settings","maps"].contains(scheme)
        else {return nil}
        return URL(string:scheme+"://")
    }
    static func schemes(_ data:Data)throws->[String] {
        guard data.count<=2097152,
              let plist=try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
              plist["CFBundleIdentifier"] is String else {throw GPError.invalid("Thiếu thông tin ứng dụng.")}
        let types=plist["CFBundleURLTypes"] as? [[String:Any]] ?? []
        let names=types.flatMap{$0["CFBundleURLSchemes"] as? [String] ?? []}
        return Array(Set(names.compactMap{url($0)?.scheme})).sorted()
    }
}
