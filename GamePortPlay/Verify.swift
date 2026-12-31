import Foundation
@main struct Verify {
 static func main() throws {
    try Check.run()
    precondition(PackagePlan.target("file.img",id:"org.nxnative.abc")=="romfs.img")
    precondition(PackagePlan.target("file.iso",id:"com.portlibrary.localdisc")=="Local Disc.iso")
    precondition(PackagePlan.target("disc.ISO",id:"org.tasm2recomp.ios")=="The Amazing Spider-Man 2.iso")
    precondition(PackagePlan.target("../file.img",id:"org.nxnative.abc")==nil)
    precondition(PackagePlan.target("save.zip",id:"unknown")==nil)
    precondition(PackagePlan.download(URL(string:"https://drive.google.com/file/d/abc/view")!).host=="drive.usercontent.google.com")
    let games = try Catalog.parse(String(contentsOfFile:CommandLine.arguments[1],encoding:.utf8))
    let ids = Set(games.map(\.id))
    guard ids.contains("fifa-21"),ids.contains("deadpool"),games.count>20 else {fatalError("Missing games")}
    print("PASS",games.count,games.flatMap{$0.actions ?? []}.count)
    try JSONEncoder().encode(games).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
 }
}
