import Foundation
@main struct Verify {
 static func main() throws {
    try Check.run()
    let games = try Catalog.parse(String(contentsOfFile:CommandLine.arguments[1],encoding:.utf8))
    let ids = Set(games.map(\.id))
    guard ids.contains("fifa-21"),ids.contains("deadpool"),games.count>20 else {fatalError("Missing games")}
    print("PASS",games.count,games.flatMap{$0.actions ?? []}.count)
    try JSONEncoder().encode(games).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
 }
}
